import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/appimage_entry.dart';
import 'app_environment.dart';
import 'errors.dart';

/// 仅在用户明确点击「启动」时执行 AppImage（以当前用户权限，不提权）。
class AppLauncher {
  AppLauncher(this.env);

  final AppEnvironment env;

  Future<void> launch(AppImageEntry entry) async {
    final file = File(entry.path);
    if (!file.existsSync()) {
      throw const AppManagerException('AppImage 文件不存在');
    }
    final stat = file.statSync();
    if ((stat.mode & 0x49) == 0) {
      throw const AppManagerException('缺少执行权限，请先修复权限');
    }
    final environment = <String, String>{};
    // 无 FUSE 的环境（容器、部分系统）使用 AppImage 官方提供的回退运行方式。
    if (!File('/dev/fuse').existsSync()) {
      environment['APPIMAGE_EXTRACT_AND_RUN'] = '1';
    }
    final workingDir = p.dirname(entry.path);
    try {
      if (entry.terminal) {
        final terminal = _findTerminal();
        if (terminal == null) {
          throw const AppManagerException('未找到可用的终端模拟器，无法启动终端应用');
        }
        await Process.start(
          terminal.path,
          terminal.argumentsFor(entry.path),
          workingDirectory: workingDir,
          environment: environment,
          mode: ProcessStartMode.detached,
        );
      } else {
        await Process.start(
          entry.path,
          const <String>[],
          workingDirectory: workingDir,
          environment: environment,
          mode: ProcessStartMode.detached,
        );
      }
    } on ProcessException catch (e) {
      throw AppManagerException('启动失败：${e.message}');
    }
  }

  _Terminal? _findTerminal() {
    for (final name in const <String>[
      'x-terminal-emulator',
      'kgx',
      'gnome-terminal',
      'konsole',
      'xfce4-terminal',
      'kitty',
      'foot',
      'alacritty',
      'xterm',
    ]) {
      final path = env.resolveOnPath(name);
      if (path == null) continue;
      final base = p.basename(path);
      if (base == 'gnome-terminal' || base == 'kgx') return _Terminal(path, (app) => <String>['--', app]);
      if (base == 'xfce4-terminal') return _Terminal(path, (app) => <String>['--command', app]);
      return _Terminal(path, (app) => <String>['-e', app]);
    }
    return null;
  }
}

class _Terminal {
  const _Terminal(this.path, this.argumentsFor);
  final String path;
  final List<String> Function(String appPath) argumentsFor;
}
