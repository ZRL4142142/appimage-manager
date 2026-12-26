import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:appimage_manager/services/app_environment.dart';
import 'package:appimage_manager/services/errors.dart';
import 'package:appimage_manager/services/update_service.dart';
import 'package:appimage_manager/state/app_state.dart';

import 'support/fake_transport.dart';
import 'support/fixtures.dart';

String desktopFor({required String name, String version = '1.0.0', String? zhName}) {
  return '''
[Desktop Entry]
Type=Application
Name=$name
${zhName == null ? '' : 'Name[zh_CN]=$zhName'}
Comment=Test application
Icon=app
Categories=Utility;
Terminal=false
X-AppImage-Version=$version
''';
}

Future<void> writeTestApp(
  String path, {
  required String name,
  String version = '1.0.0',
  String? zhName,
  bool executable = false,
}) async {
  await Directory(p.dirname(path)).create(recursive: true);
  await writeSyntheticAppImage(
    destination: path,
    desktop: desktopFor(name: name, version: version, zhName: zhName),
    files: <String, List<int>>{
      'app.png': kPngBytes,
    },
  );
  await Process.run('chmod', <String>[executable ? '755' : '644', path]);
}

void main() {
  late Directory temp;
  late AppEnvironment env;
  late FakeUpdateTransport transport;
  late UpdateService updateService;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('aim-state-');
    env = AppEnvironment.forTesting(root: temp.path, localeCode: 'zh_CN', allowInsecureUpdates: false);
    await Directory(env.libraryDir).create(recursive: true);
    transport = FakeUpdateTransport();
    updateService = UpdateService(env, transport: transport);
  });

  tearDown(() async {
    try {
      await temp.delete(recursive: true);
    } catch (_) {}
  });

  Future<AppState> makeState() async {
    final state = AppState(env: env, updateService: updateService);
    await state.initialize();
    return state;
  }

  test('scans metadata, fixes permissions and persists favorite', () async {
    final appPath = p.join(env.libraryDir, 'AuroraNotes-2.4.0-aarch64.AppImage');
    await writeTestApp(appPath, name: 'Aurora Notes', zhName: '极光笔记', version: '2.4.0');
    final state = await makeState();
    addTearDown(state.dispose);

    expect(state.entries, hasLength(1));
    final entry = state.entries.single;
    expect(entry.name, '极光笔记');
    expect(entry.version, '2.4.0');
    expect(entry.needsAttention, isTrue);
    expect(entry.iconPath, isNotNull);
    expect(entry.inLibrary, isTrue);
    expect(entry.integrated, isFalse);
    expect(entry.hasUpdateSource, isFalse);

    await state.fixPermissions(entry.id);
    expect(state.entryById(entry.id)!.isExecutable, isTrue);
    expect((await File(appPath).stat()).mode & 0x40, isNot(0));

    expect(await state.toggleFavorite(entry.id), isTrue);
    expect(state.entryById(entry.id)!.favorite, isTrue);

    final reloaded = await makeState();
    addTearDown(reloaded.dispose);
    expect(reloaded.entries.single.favorite, isTrue);
    expect(reloaded.entries.single.name, '极光笔记');
  });

  test('integrates desktop entry referencing only the AppImage path', () async {
    final appPath = p.join(env.libraryDir, 'Tool-1.0.0-aarch64.AppImage');
    await writeTestApp(appPath, name: 'Tool', executable: true);
    final state = await makeState();
    addTearDown(state.dispose);
    final id = state.entries.single.id;

    await state.integrate(id);
    expect(state.entryById(id)!.integrated, isTrue);
    final desktopFile = File(state.integrator.desktopPath(id));
    expect(desktopFile.existsSync(), isTrue);
    final content = desktopFile.readAsStringSync();
    expect(content, contains('Exec="$appPath" %U'));
    expect(content, isNot(contains('AppRun')));
    expect(content, contains('X-AppImage-Manager-Id=$id'));
    final icon = File(env.integratedIconPath(id, 'png'));
    expect(icon.existsSync(), isTrue);

    final rescanned = AppState(env: env, updateService: updateService);
    await rescanned.initialize();
    addTearDown(rescanned.dispose);
    expect(rescanned.entries.single.integrated, isTrue);

    await rescanned.removeIntegration(id);
    expect(desktopFile.existsSync(), isFalse);
    expect(rescanned.entryById(id)!.integrated, isFalse);
  });

  test('imports external AppImage into library and auto integrates', () async {
    final externalDir = Directory(p.join(temp.path, 'external'));
    await externalDir.create();
    final externalPath = p.join(externalDir.path, 'NewTool-1.5.0-aarch64.AppImage');
    await writeTestApp(externalPath, name: 'New Tool', zhName: '新工具', version: '1.5.0');
    final textPath = p.join(externalDir.path, 'notes.txt');
    await File(textPath).writeAsString('not an appimage');

    final state = await makeState();
    addTearDown(state.dispose);
    expect(state.entries, isEmpty);

    final summary = await state.importPaths(<String>[externalPath, textPath]);
    expect(summary.importedCount, 1);
    expect(summary.integratedCount, 1);
    expect(summary.skipped, <String>['notes.txt']);
    expect(summary.failed, isEmpty);

    final importedPath = p.join(env.libraryDir, 'NewTool-1.5.0-aarch64.AppImage');
    expect(File(importedPath).existsSync(), isTrue);
    expect(await File(importedPath).readAsBytes(), await File(externalPath).readAsBytes());
    expect((await File(importedPath).stat()).mode & 0x49, 0x49);
    expect(File(externalPath).existsSync(), isTrue);
    expect(state.entries, hasLength(1));
    final entry = state.entries.single;
    expect(entry.name, '新工具');
    expect(entry.version, '1.5.0');
    expect(entry.integrated, isTrue);
    expect(entry.isExecutable, isTrue);
    expect(File(state.integrator.desktopPath(entry.id)).existsSync(), isTrue);

    final second = await state.importPaths(<String>[externalPath]);
    expect(second.importedCount, 1);
    expect(File(p.join(env.libraryDir, 'NewTool-1.5.0-aarch64-2.AppImage')).existsSync(), isTrue);
    expect(state.entries, hasLength(2));
  });

  test('hides entries without deleting files and restores them', () async {
    final appPath = p.join(env.libraryDir, 'Keep-1.0.0-aarch64.AppImage');
    await writeTestApp(appPath, name: 'Keep', executable: true);
    final state = await makeState();
    addTearDown(state.dispose);
    final id = state.entries.single.id;

    await state.hideEntry(id);
    expect(state.entries, isEmpty);
    expect(File(appPath).existsSync(), isTrue);
    expect(state.config.ignoredPaths, contains(appPath));

    final again = await makeState();
    addTearDown(again.dispose);
    expect(again.entries, isEmpty);

    await again.restoreHidden();
    expect(again.entries, hasLength(1));
    expect(again.entries.single.id, id);
  });

  test('checks update feed, installs update and keeps desktop integration', () async {
    final appPath = p.join(env.libraryDir, 'Updatable-1.0.0-aarch64.AppImage');
    await writeTestApp(appPath, name: 'Updatable', zhName: '可更新应用', version: '1.0.0', executable: true);
    final remotePath = p.join(temp.path, 'remote', 'Updatable-2.0.0-aarch64.AppImage');
    await writeTestApp(remotePath, name: 'Updatable', zhName: '可更新应用', version: '2.0.0', executable: true);
    final remoteBytes = await File(remotePath).readAsBytes();
    final digest = sha256.convert(remoteBytes).toString();
    const feed = 'https://updates.example/updatable.json';
    transport.bodies[feed] = Uint8List.fromList(
      utf8.encode(
        jsonEncode(<String, dynamic>{
          'version': '2.0.0',
          'notes': '新版本',
          'assets': <String, dynamic>{
            'arm64': <String, dynamic>{
              'url': 'https://updates.example/Updatable-2.0.0-aarch64.AppImage',
              'sha256': digest,
              'size': remoteBytes.length,
            },
          },
        }),
      ),
    );
    transport.bodies['https://updates.example/Updatable-2.0.0-aarch64.AppImage'] = remoteBytes;

    final state = await makeState();
    addTearDown(state.dispose);
    final id = state.entries.single.id;
    await state.integrate(id);

    await expectLater(
      state.setUpdateFeedUrl(id, 'http://updates.example/updatable.json'),
      throwsA(isA<AppManagerException>()),
    );
    await state.setUpdateFeedUrl(id, feed);
    expect(state.entryById(id)!.updateSourceLabel, 'JSON 清单');

    final snapshot = await state.checkUpdate(id);
    expect(snapshot, isNotNull);
    expect(snapshot!.isAvailable, isTrue);
    expect(state.entryById(id)!.hasUpdate, isTrue);
    state.setSection(LibrarySection.updates);
    expect(state.visibleEntries.map((e) => e.id), <String>[id]);
    expect(state.runtimeFor(id), isNull);

    await state.installUpdate(id);
    expect(await File(appPath).readAsBytes(), remoteBytes);
    final updated = state.entryById(id)!;
    expect(updated.version, '2.0.0');
    expect(updated.hasUpdate, isFalse);
    expect(updated.integrated, isTrue);
    expect(File(state.integrator.desktopPath(id)).existsSync(), isTrue);
    final desktop = File(state.integrator.desktopPath(id)).readAsStringSync();
    expect(desktop, contains('Exec="$appPath" %U'));
    expect(state.runtimeFor(id), isNull);
  });

  test('failed update installation keeps original file and clears runtime state', () async {
    final appPath = p.join(env.libraryDir, 'Safe-1.0.0-aarch64.AppImage');
    await writeTestApp(appPath, name: 'Safe', version: '1.0.0', executable: true);
    final original = await File(appPath).readAsBytes();
    final remoteBytes = Uint8List.fromList(utf8.encode('tampered-update-payload'));
    const feed = 'https://updates.example/feed.json';
    transport.bodies[feed] = Uint8List.fromList(
      utf8.encode(
        jsonEncode(<String, dynamic>{
          'version': '2.0.0',
          'assets': <String, dynamic>{
            'aarch64': <String, dynamic>{
              'url': 'https://updates.example/Safe-2.0.0-aarch64.AppImage',
              'sha256': 'f' * 64,
              'size': remoteBytes.length,
            },
          },
        }),
      ),
    );
    transport.bodies['https://updates.example/Safe-2.0.0-aarch64.AppImage'] = remoteBytes;

    final state = await makeState();
    addTearDown(state.dispose);
    final id = state.entries.single.id;
    await state.setUpdateFeedUrl(id, feed);
    final snapshot = await state.checkUpdate(id);
    expect(snapshot!.isAvailable, isTrue);

    await expectLater(state.installUpdate(id), throwsA(isA<AppManagerException>()));
    expect(await File(appPath).readAsBytes(), original);
    expect(state.entryById(id), isNotNull);
    expect(state.runtimeFor(id), isNull);
  });
}
