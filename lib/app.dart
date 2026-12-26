import 'package:material_ui/material_ui.dart';

import 'state/app_state.dart';
import 'theme.dart';
import 'ui/home_shell.dart';

class AppImageManagerApp extends StatefulWidget {
  const AppImageManagerApp({super.key, required this.state});
  final AppState state;

  @override
  State<AppImageManagerApp> createState() => _AppImageManagerAppState();
}

class _AppImageManagerAppState extends State<AppImageManagerApp> {
  @override
  void initState() {
    super.initState();
    widget.state.initialize();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.state,
      builder: (BuildContext context, Widget? _) {
        final AppState state = widget.state;
        final ThemeMode mode = switch (state.config.themeMode) {
          'light' => ThemeMode.light,
          'dark' => ThemeMode.dark,
          _ => ThemeMode.system,
        };
        final Color seed = Color(state.config.seedColor);
        return MaterialApp(
          title: 'AppImage 管家',
          debugShowCheckedModeBanner: false,
          themeMode: mode,
          theme: AppTheme.build(brightness: Brightness.light, seedColor: seed),
          darkTheme: AppTheme.build(brightness: Brightness.dark, seedColor: seed),
          themeAnimationDuration: const Duration(milliseconds: 280),
          themeAnimationCurve: Curves.easeOutCubic,
          home: HomeShell(state: state),
        );
      },
    );
  }
}
