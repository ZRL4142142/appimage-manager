import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:appimage_manager/services/app_environment.dart';
import 'package:appimage_manager/services/appimage_inspector.dart';
import 'package:appimage_manager/utils/ids.dart';

import 'support/fixtures.dart';

void main() {
  test('inspects synthetic type-2 AppImage without executing it', () async {
    final temp = await Directory.systemTemp.createTemp('aim-inspector-');
    addTearDown(() async {
      try {
        await temp.delete(recursive: true);
      } catch (_) {}
    });
    final env = AppEnvironment.forTesting(root: temp.path);
    final appPath = p.join(env.libraryDir, 'AuroraNotes-2.4.0-aarch64.AppImage');
    await Directory(env.libraryDir).create(recursive: true);
    await writeSyntheticAppImage(
      destination: appPath,
      desktop: '''
[Desktop Entry]
Type=Application
Name=Aurora Notes
Name[zh_CN]=极光笔记
Comment=Local notes
Comment[zh_CN]=本地加密笔记
Icon=aurora-notes
Categories=Office;TextEditor;
X-AppImage-Version=2.4.0
X-AppImage-UpdateInformation=zsync|https://example.com/AuroraNotes.AppImage.zsync
''',
      files: <String, List<int>>{
        'aurora-notes.png': kPngBytes,
        '.DirIcon': kPngBytes,
      },
    );

    final inspector = AppImageInspector(env);
    final meta = await inspector.inspect(path: appPath, id: idForPath(appPath));

    expect(meta.arch, 'aarch64');
    expect(meta.appImageType, 'AppImage 2');
    expect(meta.nameFor('zh_CN'), '极光笔记');
    expect(meta.nameFor('en_US'), 'Aurora Notes');
    expect(meta.commentFor('zh_CN'), '本地加密笔记');
    expect(meta.version, '2.4.0');
    expect(meta.terminal, isFalse);
    expect(meta.categories, <String>['Office', 'TextEditor']);
    expect(meta.updateInfo, 'zsync|https://example.com/AuroraNotes.AppImage.zsync');
    expect(meta.metadataWarning, isNull);
    expect(meta.iconPath, isNotNull);
    expect(await File(meta.iconPath!).exists(), isTrue);
    expect(await File(meta.iconPath!).readAsBytes(), kPngBytes);
  });

  test('rejects SVG icons containing active content', () async {
    final temp = await Directory.systemTemp.createTemp('aim-svg-');
    addTearDown(() async {
      try {
        await temp.delete(recursive: true);
      } catch (_) {}
    });
    final env = AppEnvironment.forTesting(root: temp.path);
    final appPath = p.join(env.libraryDir, 'Evil-1.0.0-aarch64.AppImage');
    await Directory(env.libraryDir).create(recursive: true);
    await writeSyntheticAppImage(
      destination: appPath,
      desktop: '''
[Desktop Entry]
Type=Application
Name=Evil
Icon=evil
X-AppImage-Version=1.0.0
''',
      files: <String, List<int>>{
        'evil.svg': utf8Bytes('<svg xmlns="http://www.w3.org/2000/svg"><script>alert(1)</script></svg>'),
      },
    );
    final meta = await AppImageInspector(env).inspect(path: appPath, id: idForPath(appPath));
    expect(meta.nameFor('zh_CN'), 'Evil');
    expect(meta.iconPath, isNull);
  });

  test('reports warning when SquashFS data is missing', () async {
    final temp = await Directory.systemTemp.createTemp('aim-corrupt-');
    addTearDown(() async {
      try {
        await temp.delete(recursive: true);
      } catch (_) {}
    });
    final env = AppEnvironment.forTesting(root: temp.path);
    final appPath = p.join(env.libraryDir, 'Broken-1.0.AppImage');
    await Directory(env.libraryDir).create(recursive: true);
    final header = List<int>.filled(4096, 0);
    header.setRange(0, 4, <int>[0x7F, 0x45, 0x4C, 0x46]);
    header[4] = 2;
    header[5] = 1;
    header[8] = 0x41;
    header[9] = 0x49;
    header[10] = 2;
    await File(appPath).writeAsBytes(header);
    final meta = await AppImageInspector(env).inspect(path: appPath, id: idForPath(appPath));
    expect(meta.appImageType, 'AppImage 2');
    expect(meta.metadataWarning, contains('未找到 SquashFS'));
  });
}
