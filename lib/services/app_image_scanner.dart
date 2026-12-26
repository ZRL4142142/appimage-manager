import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/app_config.dart';
import '../models/appimage_entry.dart';
import '../utils/formatters.dart';
import '../utils/ids.dart';
import 'app_environment.dart';
import 'appimage_inspector.dart';
import 'desktop_integrator.dart';

/// 扫描受管目录中的 .AppImage 文件。仅读取元数据，从不执行它们。
class AppImageScanner {
  AppImageScanner(this.env, {AppImageInspector? inspector, DesktopIntegrator? integrator})
      : inspector = inspector ?? AppImageInspector(env),
        integrator = integrator ?? DesktopIntegrator(env);

  final AppEnvironment env;
  final AppImageInspector inspector;
  final DesktopIntegrator integrator;

  static const int _maxDepth = 4;
  static const int _maxFiles = 500;
  static const int _maxDirs = 1500;
  static const Set<String> _skipDirNames = <String>{
    'node_modules',
    'snap',
    'proc',
    'sys',
    'dev',
    'run',
    'lost+found',
    '__pycache__',
  };

  Future<List<AppImageEntry>> scan({
    required AppConfig config,
    void Function(int done, int total)? onProgress,
  }) async {
    final candidates = await discover(config);
    final entries = <AppImageEntry>[];
    final locale = env.localeCode;
    final metadataMap = config.metadata;

    for (int i = 0; i < candidates.length; i++) {
      final path = candidates[i];
      try {
        final type = FileSystemEntity.typeSync(path, followLinks: false);
        if (type != FileSystemEntityType.file) {
          onProgress?.call(i + 1, candidates.length);
          continue;
        }
        final fileName = p.basename(path);
        final id = idForPath(path);
        final meta = await inspector.inspect(path: path, id: id);
        final stat = File(path).statSync();
        final userData = metadataMap[id] ?? const AppMetadata();
        final displayName = meta.nameFor(locale) ?? friendlyNameFromFile(fileName);
        final commentRaw = meta.commentFor(locale);
        final comment = commentRaw == null || commentRaw.trim().isEmpty
            ? null
            : sanitizeSingleLine(commentRaw, maxLength: 400);
        final versionRaw = meta.version == null ? null : sanitizeSingleLine(meta.version, maxLength: 48);
        final updateInfoRaw = meta.updateInfo == null ? null : sanitizeSingleLine(meta.updateInfo, maxLength: 1024);
        entries.add(
          AppImageEntry(
            id: id,
            path: path,
            fileName: fileName,
            name: sanitizeSingleLine(displayName, maxLength: 128).isEmpty
                ? friendlyNameFromFile(fileName)
                : sanitizeSingleLine(displayName, maxLength: 128),
            comment: comment,
            version: versionRaw == null || versionRaw.isEmpty ? null : versionRaw,
            categories: meta.categories,
            arch: meta.arch,
            appImageType: meta.appImageType,
            sizeBytes: stat.size,
            modifiedAt: stat.modified,
            isExecutable: (stat.mode & 0x49) != 0,
            inLibrary: pathIsSameOrInside(path, config.libraryDir),
            integrated: integrator.isIntegrated(id, path),
            terminal: meta.terminal,
            iconPath: meta.iconPath,
            metadataWarning: meta.metadataWarning,
            updateInfo: updateInfoRaw == null || updateInfoRaw.isEmpty ? null : updateInfoRaw,
            desktopFilePath: integrator.desktopPath(id),
            favorite: userData.favorite,
            addedAt: userData.addedAtMs == null ? null : DateTime.fromMillisecondsSinceEpoch(userData.addedAtMs!),
            lastLaunchedAt: userData.lastLaunchedAtMs == null
                ? null
                : DateTime.fromMillisecondsSinceEpoch(userData.lastLaunchedAtMs!),
            launchCount: userData.launchCount,
            updateFeedUrl: userData.updateFeedUrl,
            update: userData.update,
          ),
        );
      } catch (_) {
        // 无权限或损坏的文件直接跳过，不中断整个扫描。
      }
      onProgress?.call(i + 1, candidates.length);
    }
    return entries;
  }

  Future<List<String>> discover(AppConfig config) async {
    final libraryDir = p.normalize(p.absolute(config.libraryDir));
    final ignored = config.ignoredPaths.map((e) => p.normalize(p.absolute(e))).toSet();
    final seenFiles = <String>{};
    final seenDirs = <String>{};
    final out = <String>[];
    int visitedDirs = 0;

    Future<void> walk(String rawDir, int depth) async {
      if (out.length >= _maxFiles || visitedDirs >= _maxDirs) return;
      final dirPath = p.normalize(p.absolute(rawDir));
      if (!seenDirs.add(dirPath)) return;
      if (dirPath != '/' && pathIsSameOrInside(libraryDir, dirPath) && dirPath != libraryDir) {
        // 允许扫描库目录的上级目录，但避免重复。
      }
      if (FileSystemEntity.typeSync(dirPath, followLinks: false) != FileSystemEntityType.directory) return;
      visitedDirs++;
      List<FileSystemEntity> children;
      try {
        children = await Directory(dirPath).list(followLinks: false).toList();
      } catch (_) {
        return;
      }
      children.sort((a, b) => a.path.compareTo(b.path));
      for (final entity in children) {
        if (out.length >= _maxFiles) break;
        final name = p.basename(entity.path);
        if (entity is Link) continue; // 不跟随符号链接，避免越界访问
        if (entity is Directory) {
          if (name.startsWith('.')) continue;
          if (_skipDirNames.contains(name)) continue;
          if (depth + 1 > _maxDepth) continue;
          await walk(entity.path, depth + 1);
        } else if (entity is File) {
          if (!name.toLowerCase().endsWith('.appimage')) continue;
          final normalized = p.normalize(p.absolute(entity.path));
          if (ignored.contains(normalized)) continue;
          if (!seenFiles.add(normalized)) continue;
          out.add(normalized);
        }
      }
    }

    await walk(libraryDir, 0);
    final extras = config.extraScanDirs.map((e) => p.normalize(p.absolute(e))).toSet().toList()..sort();
    for (final extra in extras) {
      if (extra == libraryDir) continue;
      await walk(extra, 0);
    }
    return out;
  }
}
