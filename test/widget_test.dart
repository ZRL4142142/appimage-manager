import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:appimage_manager/services/app_environment.dart';
import 'package:appimage_manager/state/app_state.dart';
import 'package:appimage_manager/ui/home_shell.dart';

void main() {
  testWidgets('HomeShell renders empty library state', (WidgetTester tester) async {
    final Directory temp = Directory.systemTemp.createTempSync('appimage-manager-widget-');
    addTearDown(() {
      try {
        temp.deleteSync(recursive: true);
      } catch (_) {}
    });
    final AppState state = AppState(
      env: AppEnvironment(
        home: temp.path,
        configDir: '${temp.path}/config',
        dataDir: '${temp.path}/data',
        cacheDir: '${temp.path}/cache',
        libraryDir: '${temp.path}/Applications',
        applicationsDir: '${temp.path}/applications',
        iconsDir: '${temp.path}/icons',
        defaultExtraDirs: const <String>[],
        localeCode: 'zh_CN',
      ),
    );
    addTearDown(state.dispose);

    await tester.binding.setSurfaceSize(const Size(1320, 860));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(MaterialApp(home: HomeShell(state: state)));
    await tester.pump();

    expect(find.text('AppImage 管家'), findsOneWidget);
    expect(find.text('全部应用'), findsWidgets);
    expect(find.text('应用库还是空的'), findsOneWidget);
    expect(find.text('添加 AppImage'), findsWidgets);
  });
}
