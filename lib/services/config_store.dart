import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/app_config.dart';
import 'app_environment.dart';

/// 读写 ~/.config/appimage-manager/config.json，采用临时文件 + 原子重命名。
class ConfigStore {
  ConfigStore(this.env);

  final AppEnvironment env;

  AppConfig defaults() {
    return AppConfig(
      libraryDir: env.libraryDir,
      extraScanDirs: List<String>.from(env.defaultExtraDirs),
    );
  }

  Future<AppConfig> load() async {
    final file = File(env.configFilePath);
    try {
      if (!await file.exists()) return defaults();
      final stat = await file.stat();
      if (stat.size > 2 * 1024 * 1024) return defaults();
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return defaults();
      return AppConfig.fromJson(
        Map<String, dynamic>.from(decoded),
        fallbackLibraryDir: env.libraryDir,
        fallbackExtraDirs: env.defaultExtraDirs,
      );
    } catch (_) {
      // 配置文件损坏时保留副本，避免用户数据被静默覆盖。
      try {
        if (await file.exists()) {
          final stamp = DateTime.now().millisecondsSinceEpoch;
          final backup = p.join(env.configDir, 'config.corrupt-$stamp.json');
          await file.rename(backup);
        }
      } catch (_) {}
      return defaults();
    }
  }

  Future<void> save(AppConfig config) async {
    await Directory(env.configDir).create(recursive: true);
    final target = File(env.configFilePath);
    final tmp = File(p.join(env.configDir, 'config.json.tmp'));
    final encoder = const JsonEncoder.withIndent('  ');
    await tmp.writeAsString(encoder.convert(config.toJson()), flush: true);
    await tmp.rename(target.path);
  }
}
