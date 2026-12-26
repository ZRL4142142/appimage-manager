import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'services/app_environment.dart';
import 'state/app_state.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final AppEnvironment env = AppEnvironment.detect();
  final AppState state = AppState(env: env);
  runApp(AppImageManagerApp(state: state));
}
