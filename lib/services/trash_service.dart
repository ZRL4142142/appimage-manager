import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'app_environment.dart';

class TrashResult {
  const TrashResult(this.success, [this.message]);
  final bool success;
  final String? message;
}

/// 通过 gio trash 将文件移入桌面回收站；失败时不回退到永久删除。
class TrashService {
  TrashService(this.env);

  final AppEnvironment env;

  Future<TrashResult> moveToTrash(String path) async {
    final tool = env.resolveGio();
    final exists = tool.contains('/') ? File(tool).existsSync() : env.resolveOnPath(tool) != null;
    if (!exists) return const TrashResult(false, '未找到 gio，无法移至回收站');
    try {
      final result = await Process.run(
        tool,
        <String>['trash', '--', path],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      ).timeout(const Duration(seconds: 20));
      final stillThere = File(path).existsSync() || Directory(path).existsSync();
      if (result.exitCode == 0 && !stillThere) return const TrashResult(true);
      final err = (result.stderr as String? ?? '').trim();
      return TrashResult(false, err.isEmpty ? '回收站操作失败（退出码 ${result.exitCode}）' : err);
    } on ProcessException catch (e) {
      return TrashResult(false, '移至回收站失败：${e.message}');
    } on TimeoutException {
      return const TrashResult(false, '移至回收站超时');
    }
  }
}
