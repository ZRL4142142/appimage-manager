import 'package:flutter_test/flutter_test.dart';

import 'package:appimage_manager/utils/desktop_entry_codec.dart';

void main() {
  group('desktop entry codec', () {
    test('parses localized fields and rejects unsafe categories', () {
      final data = parseDesktopEntry('''
[Desktop Entry]
Type=Application
Name=Aurora Notes
Name[zh_CN]=极光笔记
Comment=Notes
Comment[zh_CN]=本地笔记
Icon=aurora-notes
X-AppImage-Version=2.4.0
Categories=Office;TextEditor;bad cat;../Exec;
Terminal=true
X-AppImage-UpdateInformation=zsync|https://example.com/app.zsync
''');
      expect(data, isNotNull);
      expect(data!.names[''], 'Aurora Notes');
      expect(data.localizedName('zh_CN'), '极光笔记');
      expect(data.localizedName('zh_TW'), 'Aurora Notes');
      expect(data.localizedComment('zh_CN'), '本地笔记');
      expect(data.version, '2.4.0');
      expect(data.terminal, isTrue);
      expect(data.categories, <String>['Office', 'TextEditor']);
      expect(data.updateInformation, 'zsync|https://example.com/app.zsync');
    });

    test('returns null when no valid Name exists', () {
      expect(parseDesktopEntry('[Desktop Entry]\nType=Application\nIcon=x\n'), isNull);
    });

    test('generates desktop entry pointing to the AppImage path only', () {
      const spec = DesktopEntrySpec(
        name: '极光 笔记',
        comment: 'A "quoted" comment',
        execPath: '/home/user/My Apps/Aurora "Notes".AppImage',
        iconPath: '/home/user/.local/share/appimage-manager/icons/abc.png',
        managerId: 'abc',
        version: '2.4.0',
        categories: <String>['Office', 'TextEditor'],
      );
      final entry = buildDesktopEntry(spec);
      expect(entry, contains('[Desktop Entry]'));
      expect(entry, contains('Name=极光 笔记'));
      expect(entry, contains('Exec="/home/user/My Apps/Aurora \\"Notes\\".AppImage" %U'));
      expect(entry, isNot(contains('AppRun')));
      expect(entry, contains('X-AppImage-Manager-Id=abc'));
      expect(entry, contains('X-AppImage-Manager-Path=/home/user/My Apps/Aurora "Notes".AppImage'));
      expect(entry, contains('Categories=Office;TextEditor;'));
      expect(entry.split('\n').where((line) => line.startsWith('Exec=')).length, 1);
    });

    test('quotes percent signs per Desktop Entry spec', () {
      expect(quoteDesktopExec('/home/u/100% App.AppImage'), '"/home/u/100%% App.AppImage"');
    });
  });
}
