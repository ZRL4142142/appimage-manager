import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/appimage_entry.dart';
import '../utils/desktop_entry_codec.dart';
import 'app_environment.dart';
import 'errors.dart';

/// 管理 ~/.local/share/applications 下由本管理器拥有的 .desktop 文件与图标副本。
class DesktopIntegrator {
  DesktopIntegrator(this.env);

  final AppEnvironment env;

  String desktopFileName(String id) => 'appimage-manager-$id.desktop';
  String desktopPath(String id) => p.join(env.applicationsDir, desktopFileName(id));

  bool isIntegrated(String id, String appPath) {
    try {
      final file = File(desktopPath(id));
      if (!file.existsSync()) return false;
      final stat = file.statSync();
      if (stat.size > 128 * 1024) return false;
      final content = file.readAsStringSync();
      final expected = 'X-AppImage-Manager-Path=${escapeDesktopString(appPath.replaceAll(RegExp(r'[\r\n]'), ''))}';
      return content.split('\n').any((line) => line.trim() == expected);
    } catch (_) {
      return false;
    }
  }

  Future<String> integrate(AppImageEntry entry) async {
    final safePath = entry.path.replaceAll(RegExp(r'[\r\n]'), '');
    if (!await File(safePath).exists()) {
      throw const AppManagerException('AppImage 文件不存在，无法添加到应用菜单');
    }
    await Directory(env.applicationsDir).create(recursive: true);
    await Directory(env.iconsDir).create(recursive: true);

    String? copiedExt;
    String iconValue = 'application-x-executable';
    final sourceIcon = entry.iconPath;
    if (sourceIcon != null) {
      final ext = p.extension(sourceIcon).toLowerCase().replaceFirst('.', '');
      final source = File(sourceIcon);
      if (const <String>['png', 'svg', 'jpg'].contains(ext) && await source.exists()) {
        final stat = await source.stat();
        if (stat.size > 0 && stat.size <= 5 * 1024 * 1024) {
          final target = File(env.integratedIconPath(entry.id, ext));
          final tmp = File('${target.path}.tmp');
          await tmp.writeAsBytes(await source.readAsBytes(), flush: true);
          await tmp.rename(target.path);
          copiedExt = ext;
          iconValue = target.path;
        }
      }
    }
    await _removeIcons(entry.id, keepExt: copiedExt);

    final spec = DesktopEntrySpec(
      name: sanitizeDesktopValue(entry.name, maxLength: 128),
      comment: entry.comment,
      execPath: safePath,
      iconPath: iconValue,
      managerId: entry.id,
      version: entry.version,
      categories: entry.categories,
      terminal: entry.terminal,
    );
    final target = desktopPath(entry.id);
    final tmp = File('$target.tmp');
    await tmp.writeAsString(buildDesktopEntry(spec), flush: true);
    await tmp.rename(target);
    await _refreshDesktopDatabase();
    return target;
  }

  Future<void> remove(String id) async {
    final target = File(desktopPath(id));
    try {
      if (await target.exists()) await target.delete();
    } catch (_) {}
    await _removeIcons(id, keepExt: null);
    await _refreshDesktopDatabase();
  }

  Future<void> _removeIcons(String id, {String? keepExt}) async {
    for (final ext in const <String>['png', 'svg', 'jpg', 'jpeg']) {
      if (ext == keepExt) continue;
      try {
        final file = File(env.integratedIconPath(id, ext));
        if (await file.exists()) await file.delete();
      } catch (_) {}
    }
  }

  Future<void> _refreshDesktopDatabase() async {
    final tool = env.resolveOnPath('update-desktop-database') ?? env.resolveTool('update-desktop-database');
    if (!tool.contains('/')) return;
    try {
      await Process.run(tool, <String>[env.applicationsDir], stdoutEncoding: utf8, stderrEncoding: utf8)
          .timeout(const Duration(seconds: 8));
    } catch (_) {
      // 数据库刷新失败不影响 desktop 文件本身。
    }
  }
}
