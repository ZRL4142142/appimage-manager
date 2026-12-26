import 'package:material_ui/material_ui.dart';

/// 统一的浮动 SnackBar 提示。
void showAppSnack(
  BuildContext context,
  String message, {
  bool error = false,
  SnackBarAction? action,
  Duration? duration,
}) {
  final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  final ColorScheme scheme = Theme.of(context).colorScheme;
  messenger.hideCurrentSnackBar();
  if (error) {
    messenger.showSnackBar(
      SnackBar(
        backgroundColor: scheme.errorContainer,
        duration: duration ?? const Duration(seconds: 5),
        action: action,
        content: Row(
          children: <Widget>[
            Icon(Icons.error_outline_rounded, size: 18, color: scheme.onErrorContainer),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: scheme.onErrorContainer,
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ),
          ],
        ),
      ),
    );
    return;
  }
  messenger.showSnackBar(
    SnackBar(
      duration: duration ?? const Duration(seconds: 3),
      action: action,
      content: Row(
        children: <Widget>[
          Icon(Icons.check_circle_rounded, size: 18, color: scheme.inversePrimary),
          const SizedBox(width: 10),
          Expanded(child: Text(message)),
        ],
      ),
    ),
  );
}
