import 'package:flutter/services.dart';

/// 与 linux/runner/my_application.cc 中的 GTK 拖放支持通信。
class NativeBridge {
  static const MethodChannel _channel = MethodChannel('appimage_manager/window');
  static bool _registered = false;

  static void registerFileDropHandler(void Function(List<String> paths) onFilesDropped) {
    if (_registered) return;
    _registered = true;
    _channel.setMethodCallHandler((MethodCall call) async {
      if (call.method != 'filesDropped') return null;
      final raw = call.arguments;
      final paths = <String>[];
      if (raw is List) {
        for (final item in raw) {
          if (item is! String) continue;
          try {
            final uri = Uri.parse(item);
            if (uri.scheme == 'file') {
              paths.add(uri.toFilePath());
            }
          } catch (_) {
            // 忽略无法解析的 URI。
          }
        }
      }
      if (paths.isNotEmpty) onFilesDropped(paths);
      return null;
    });
  }

  static void dispose() {
    if (!_registered) return;
    _registered = false;
    _channel.setMethodCallHandler(null);
  }
}
