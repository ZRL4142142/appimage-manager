import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:appimage_manager/models/appimage_entry.dart';
import 'package:appimage_manager/services/app_environment.dart';
import 'package:appimage_manager/services/errors.dart';
import 'package:appimage_manager/services/update_service.dart';

import 'support/fake_transport.dart';

AppImageEntry entryFor(String path, {String? version = '1.0.0'}) {
  return AppImageEntry(
    id: 'entry-id',
    path: path,
    fileName: p.basename(path),
    name: 'Test App',
    arch: 'aarch64',
    appImageType: 'AppImage 2',
    sizeBytes: File(path).lengthSync(),
    modifiedAt: DateTime.now(),
    isExecutable: true,
    inLibrary: true,
    integrated: false,
    version: version,
  );
}

void main() {
  group('UpdateService JSON manifest', () {
    late Directory temp;
    late AppEnvironment env;
    late FakeUpdateTransport transport;
    late UpdateService service;
    late String appPath;
    final Uint8List oldBytes = Uint8List.fromList(utf8.encode('old-appimage-content'));
    final Uint8List newBytes = Uint8List.fromList(utf8.encode('new-appimage-content-' * 120));

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('aim-update-');
      env = AppEnvironment.forTesting(root: temp.path, allowInsecureUpdates: false);
      await Directory(env.libraryDir).create(recursive: true);
      appPath = p.join(env.libraryDir, 'Test-1.0.0-aarch64.AppImage');
      await File(appPath).writeAsBytes(oldBytes);
      transport = FakeUpdateTransport();
      service = UpdateService(env, transport: transport, now: () => DateTime.fromMillisecondsSinceEpoch(1700000000000));
    });

    tearDown(() async {
      try {
        await temp.delete(recursive: true);
      } catch (_) {}
    });

    void putManifest(Map<String, dynamic> manifest, {String path = 'https://updates.example/app.json'}) {
      transport.bodies[path] = Uint8List.fromList(utf8.encode(jsonEncode(manifest)));
    }

    Map<String, dynamic> manifest({String version = '2.0.0', String? digestHex, int? size}) {
      return <String, dynamic>{
        'version': version,
        'notes': '修复若干问题',
        'assets': <String, dynamic>{
          'aarch64': <String, dynamic>{
            'url': 'https://updates.example/Test-2.0.0-aarch64.AppImage',
            'sha256': digestHex ?? sha256.convert(newBytes).toString(),
            'size': ?size,
          },
        },
      };
    }

    test('checks manifest, verifies sha256 and atomically installs', () async {
      putManifest(manifest(size: newBytes.length));
      transport.bodies['https://updates.example/Test-2.0.0-aarch64.AppImage'] = newBytes;
      final entry = entryFor(appPath).copyWith(updateFeedUrl: 'https://updates.example/app.json');

      final snapshot = await service.checkForUpdate(entry);
      expect(snapshot.isAvailable, isTrue);
      expect(snapshot.latestVersion, '2.0.0');
      expect(snapshot.digestAlgorithm, 'sha256');
      expect(snapshot.digest, sha256.convert(newBytes).toString());
      expect(snapshot.sizeBytes, newBytes.length);
      expect(snapshot.notes, '修复若干问题');

      final phases = <String>[];
      await service.installUpdate(entry, snapshot, onProgress: (phase, progress) => phases.add(phase));
      expect(await File(appPath).readAsBytes(), newBytes);
      expect(phases, containsAll(<String>['downloading', 'installing', 'done']));
      final mode = (await File(appPath).stat()).mode & 0x1FF;
      expect(mode & 0x49, 0x49, reason: '更新后的 AppImage 应具备执行权限');
      final leftovers = temp.listSync(recursive: true).whereType<File>().where((f) => f.path.contains('.update-') || f.path.contains('.backup-'));
      expect(leftovers, isEmpty);
    });

    test('rejects SHA-256 mismatch and keeps original file intact', () async {
      final badDigest = '0' * 64;
      putManifest(manifest(digestHex: badDigest));
      transport.bodies['https://updates.example/Test-2.0.0-aarch64.AppImage'] = newBytes;
      final entry = entryFor(appPath).copyWith(updateFeedUrl: 'https://updates.example/app.json');
      final snapshot = await service.checkForUpdate(entry);
      expect(snapshot.isAvailable, isTrue);

      await expectLater(
        service.installUpdate(entry, snapshot),
        throwsA(isA<AppManagerException>().having((e) => e.message, 'message', contains('校验失败'))),
      );
      expect(await File(appPath).readAsBytes(), oldBytes);
      final leftovers = temp.listSync(recursive: true).whereType<File>().where((f) => f.path.contains('.update-') || f.path.contains('.backup-'));
      expect(leftovers, isEmpty);
    });

    test('rejects size mismatch and keeps original file intact', () async {
      putManifest(manifest(size: newBytes.length + 1));
      transport.bodies['https://updates.example/Test-2.0.0-aarch64.AppImage'] = newBytes;
      final entry = entryFor(appPath).copyWith(updateFeedUrl: 'https://updates.example/app.json');
      final snapshot = await service.checkForUpdate(entry);
      await expectLater(
        service.installUpdate(entry, snapshot),
        throwsA(isA<AppManagerException>().having((e) => e.message, 'message', contains('文件大小'))),
      );
      expect(await File(appPath).readAsBytes(), oldBytes);
    });

    test('refuses manifest without sha256', () async {
      final bad = manifest();
      (bad['assets'] as Map<String, dynamic>)['aarch64'] = <String, dynamic>{
        'url': 'https://updates.example/Test-2.0.0-aarch64.AppImage',
      };
      putManifest(bad);
      final snapshot = await service.checkForUpdate(entryFor(appPath).copyWith(updateFeedUrl: 'https://updates.example/app.json'));
      expect(snapshot.isError, isTrue);
      expect(snapshot.error, contains('sha256'));
    });

    test('refuses insecure HTTP update sources', () async {
      final entry = entryFor(appPath).copyWith(updateFeedUrl: 'http://updates.example/app.json');
      final snapshot = await service.checkForUpdate(entry);
      expect(snapshot.isError, isTrue);
      expect(snapshot.error, contains('HTTPS'));
      expect(transport.requested, isEmpty);
    });

    test('reports up to date for older manifest and for matching hash', () async {
      final entry = entryFor(appPath).copyWith(updateFeedUrl: 'https://updates.example/app.json');
      putManifest(manifest(version: '0.9.0'));
      expect((await service.checkForUpdate(entry)).isUpToDate, isTrue);

      final current = Uint8List.fromList(oldBytes);
      putManifest(manifest(version: '1.0.0', digestHex: sha256.convert(current).toString()));
      expect((await service.checkForUpdate(entry)).isUpToDate, isTrue);
    });

    test('offers re-release when version matches but hash differs', () async {
      putManifest(manifest(version: '1.0.0', digestHex: sha256.convert(newBytes).toString()));
      final snapshot = await service.checkForUpdate(entryFor(appPath).copyWith(updateFeedUrl: 'https://updates.example/app.json'));
      expect(snapshot.isAvailable, isTrue);
      expect(snapshot.latestVersion, '1.0.0');
    });
  });

  group('UpdateService zsync', () {
    test('checks zsync control and installs with SHA-1 verification', () async {
      final temp = await Directory.systemTemp.createTemp('aim-zsync-');
      addTearDown(() async {
        try {
          await temp.delete(recursive: true);
        } catch (_) {}
      });
      final env = AppEnvironment.forTesting(root: temp.path, allowInsecureUpdates: false);
      await Directory(env.libraryDir).create(recursive: true);
      final appPath = p.join(env.libraryDir, 'Orbit-1.0.0-aarch64.AppImage');
      await File(appPath).writeAsString('old');
      final remote = Uint8List.fromList(utf8.encode('zsync-new-build-content'));
      final transport = FakeUpdateTransport();
      final entry = entryFor(appPath).copyWith(
        updateInfo: 'zsync|https://updates.example/Orbit-2.1.0-aarch64.AppImage.zsync',
      );
      transport.bodies['https://updates.example/Orbit-2.1.0-aarch64.AppImage.zsync'] = Uint8List.fromList(
        utf8.encode('''
zsync: 0.6.2
Filename: Orbit-2.1.0-aarch64.AppImage
Length: ${remote.length}
SHA-1: ${sha1.convert(remote)}
URL: https://updates.example/Orbit-2.1.0-aarch64.AppImage

'''),
      );
      transport.bodies['https://updates.example/Orbit-2.1.0-aarch64.AppImage'] = remote;
      final service = UpdateService(env, transport: transport);

      final snapshot = await service.checkForUpdate(entry);
      expect(snapshot.isAvailable, isTrue);
      expect(snapshot.latestVersion, '2.1.0');
      expect(snapshot.digestAlgorithm, 'sha1');
      expect(snapshot.digest, sha1.convert(remote).toString());
      expect(snapshot.sizeBytes, remote.length);

      await service.installUpdate(entry, snapshot);
      expect(await File(appPath).readAsBytes(), remote);
    });
  });
}
