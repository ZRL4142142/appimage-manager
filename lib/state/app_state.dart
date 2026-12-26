import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../models/app_config.dart';
import '../models/appimage_entry.dart';
import '../models/update_models.dart';
import '../services/app_environment.dart';
import '../services/app_image_scanner.dart';
import '../services/app_launcher.dart';
import '../services/config_store.dart';
import '../services/desktop_integrator.dart';
import '../services/errors.dart';
import '../services/trash_service.dart';
import '../services/update_service.dart';
import '../utils/category_utils.dart';
import '../utils/elf_reader.dart';
import '../utils/formatters.dart';

enum LibrarySection { all, favorites, integrated, updates, attention, settings }

enum LibraryFilter { all, integrated, notIntegrated, attention }

enum LibrarySortMode { name, modified, size, lastLaunched }

enum UpdatePhase { checking, downloading, installing }

class UpdateRuntimeState {
  const UpdateRuntimeState({required this.phase, this.progress, this.message});
  final UpdatePhase phase;
  final double? progress;
  final String? message;
}

class ImportProgress {
  const ImportProgress({
    required this.fileName,
    required this.index,
    required this.total,
    required this.copiedBytes,
    required this.totalBytes,
  });

  final String fileName;
  final int index;
  final int total;
  final int copiedBytes;
  final int? totalBytes;

  double? get fraction {
    if (totalBytes == null || totalBytes! <= 0) return null;
    return (copiedBytes / totalBytes!).clamp(0.0, 1.0);
  }
}

class ImportSummary {
  ImportSummary({
    required this.importedPaths,
    required this.skipped,
    required this.failed,
    required this.integratedCount,
  });

  final List<String> importedPaths;
  final List<String> skipped;
  final List<String> failed;
  final int integratedCount;

  int get importedCount => importedPaths.length;
  bool get hasIssues => skipped.isNotEmpty || failed.isNotEmpty;
}

class AppState extends ChangeNotifier {
  AppState({
    required this.env,
    ConfigStore? configStore,
    AppImageScanner? scanner,
    DesktopIntegrator? integrator,
    AppLauncher? launcher,
    TrashService? trashService,
    UpdateService? updateService,
  })  : _configStore = configStore ?? ConfigStore(env),
        integrator = integrator ?? DesktopIntegrator(env),
        launcher = launcher ?? AppLauncher(env),
        trashService = trashService ?? TrashService(env),
        updateService = updateService ?? UpdateService(env),
        _scanner = scanner ?? AppImageScanner(env) {
    config = _configStore.defaults();
  }

  final AppEnvironment env;
  final ConfigStore _configStore;
  final AppImageScanner _scanner;
  final DesktopIntegrator integrator;
  final AppLauncher launcher;
  final TrashService trashService;
  final UpdateService updateService;

  late AppConfig config;
  List<AppImageEntry> entries = const <AppImageEntry>[];

  bool _initialized = false;
  bool get initialized => _initialized;

  bool _scanning = false;
  bool get scanning => _scanning;
  bool _scanQueued = false;
  Future<void>? _activeScan;
  String? scanProgress;
  String? scanError;

  LibrarySection _section = LibrarySection.all;
  LibrarySection get section => _section;

  LibraryFilter _filter = LibraryFilter.all;
  LibraryFilter get filter => _filter;

  String _query = '';
  String get query => _query;

  ImportProgress? importProgress;
  bool get isImporting => importProgress != null;

  final Map<String, UpdateRuntimeState> _updateRuntime = <String, UpdateRuntimeState>{};
  UpdateRuntimeState? runtimeFor(String id) => _updateRuntime[id];

  bool _checkingAll = false;
  bool get checkingAll => _checkingAll;

  final StreamController<String> _messages = StreamController<String>.broadcast();
  Stream<String> get messages => _messages.stream;

  Future<void>? _initializeFuture;

  LibrarySortMode get sortMode => switch (config.sortMode) {
        'modified' => LibrarySortMode.modified,
        'size' => LibrarySortMode.size,
        'lastLaunched' => LibrarySortMode.lastLaunched,
        _ => LibrarySortMode.name,
      };

  bool get isListView => config.viewMode == 'list';

  // ---------------------------------------------------------------------------
  // 初始化与扫描
  // ---------------------------------------------------------------------------

  Future<void> initialize() => _initializeFuture ??= _doInitialize();

  Future<void> _doInitialize() async {
    try {
      config = await _configStore.load();
    } catch (_) {
      config = _configStore.defaults();
    }
    await _ensureDirectories();
    _initialized = true;
    notifyListeners();
    await scan();
    if (config.autoCheckUpdates) {
      unawaited(_autoCheckAfterStart());
    }
  }

  Future<void> _ensureDirectories() async {
    for (final dir in <String>[
      env.configDir,
      env.metaCacheDir,
      env.iconCacheDir,
      config.libraryDir,
      env.applicationsDir,
      env.iconsDir,
    ]) {
      try {
        await Directory(dir).create(recursive: true);
      } catch (_) {}
    }
  }

  Future<void> _autoCheckAfterStart() async {
    final hasSources = entries.any((e) => resolveUpdateSource(e) != null);
    if (!hasSources) return;
    await checkAllUpdates(silent: true);
  }

  /// 重新扫描。扫描期间再次调用会排队并在当前周期内合并执行。
  Future<void> scan({bool silent = false}) async {
    if (_scanning) {
      _scanQueued = true;
      await _activeScan;
      return;
    }
    _scanning = true;
    final completer = Completer<void>();
    _activeScan = completer.future;
    notifyListeners();
    try {
      do {
        _scanQueued = false;
        await _performScan();
      } while (_scanQueued);
    } finally {
      _scanning = false;
      _activeScan = null;
      scanProgress = null;
      notifyListeners();
      if (!completer.isCompleted) completer.complete();
    }
  }

  Future<void> _performScan() async {
    scanError = null;
    try {
      final result = await _scanner.scan(
        config: config,
        onProgress: (done, total) {
          scanProgress = total > 0 ? '正在解析 $done / $total' : null;
          notifyListeners();
        },
      );
      entries = result;
    } catch (e) {
      scanError = '扫描应用时出错：$e';
    }
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // 可见列表与计数
  // ---------------------------------------------------------------------------

  List<AppImageEntry> get visibleEntries {
    Iterable<AppImageEntry> list = entries;
    switch (_section) {
      case LibrarySection.all:
        switch (_filter) {
          case LibraryFilter.all:
            break;
          case LibraryFilter.integrated:
            list = list.where((e) => e.integrated);
          case LibraryFilter.notIntegrated:
            list = list.where((e) => !e.integrated);
          case LibraryFilter.attention:
            list = list.where((e) => e.needsAttention);
        }
      case LibrarySection.favorites:
        list = list.where((e) => e.favorite);
      case LibrarySection.integrated:
        list = list.where((e) => e.integrated);
      case LibrarySection.updates:
        list = list.where((e) => e.hasUpdate);
      case LibrarySection.attention:
        list = list.where((e) => e.needsAttention);
      case LibrarySection.settings:
        return const <AppImageEntry>[];
    }
    final tokens = _query
        .trim()
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((token) => token.isNotEmpty)
        .toList(growable: false);
    if (tokens.isNotEmpty) {
      list = list.where((e) {
        final haystack = <String>[
          e.name,
          e.fileName,
          e.comment ?? '',
          e.categories.join(' '),
          categoryLabels(e.categories, max: 4).join(' '),
          e.path,
          e.version ?? '',
          e.arch,
          e.appImageType,
        ].join(' ').toLowerCase();
        return tokens.every(haystack.contains);
      });
    }
    final out = list.toList();
    out.sort(_compareEntries);
    return out;
  }

  int _compareEntries(AppImageEntry a, AppImageEntry b) {
    int cmp;
    switch (sortMode) {
      case LibrarySortMode.name:
        cmp = compareNatural(a.name, b.name);
      case LibrarySortMode.modified:
        cmp = b.modifiedAt.compareTo(a.modifiedAt);
      case LibrarySortMode.size:
        cmp = b.sizeBytes.compareTo(a.sizeBytes);
      case LibrarySortMode.lastLaunched:
        final aTime = a.lastLaunchedAt?.millisecondsSinceEpoch ?? -1;
        final bTime = b.lastLaunchedAt?.millisecondsSinceEpoch ?? -1;
        cmp = bTime.compareTo(aTime);
    }
    if (cmp != 0) return cmp;
    return compareNatural(a.name, b.name);
  }

  AppImageEntry? entryById(String id) {
    for (final entry in entries) {
      if (entry.id == id) return entry;
    }
    return null;
  }

  int countForSection(LibrarySection section) {
    return switch (section) {
      LibrarySection.all => entries.length,
      LibrarySection.favorites => entries.where((e) => e.favorite).length,
      LibrarySection.integrated => entries.where((e) => e.integrated).length,
      LibrarySection.updates => entries.where((e) => e.hasUpdate).length,
      LibrarySection.attention => entries.where((e) => e.needsAttention).length,
      LibrarySection.settings => 0,
    };
  }

  int countForFilter(LibraryFilter filter) {
    return switch (filter) {
      LibraryFilter.all => entries.length,
      LibraryFilter.integrated => entries.where((e) => e.integrated).length,
      LibraryFilter.notIntegrated => entries.where((e) => !e.integrated).length,
      LibraryFilter.attention => entries.where((e) => e.needsAttention).length,
    };
  }

  int get totalSizeBytes => entries.fold<int>(0, (sum, e) => sum + e.sizeBytes);

  // ---------------------------------------------------------------------------
  // 视图状态
  // ---------------------------------------------------------------------------

  void setSection(LibrarySection section) {
    if (_section == section) return;
    _section = section;
    _filter = LibraryFilter.all;
    notifyListeners();
  }

  void setFilter(LibraryFilter filter) {
    if (_filter == filter) return;
    _filter = filter;
    notifyListeners();
  }

  void setQuery(String query) {
    if (_query == query) return;
    _query = query;
    notifyListeners();
  }

  void clearQueryAndFilter() {
    _query = '';
    _filter = LibraryFilter.all;
    notifyListeners();
  }

  Future<void> setSortMode(LibrarySortMode mode) async {
    final value = switch (mode) {
      LibrarySortMode.name => 'name',
      LibrarySortMode.modified => 'modified',
      LibrarySortMode.size => 'size',
      LibrarySortMode.lastLaunched => 'lastLaunched',
    };
    if (config.sortMode == value) return;
    config = config.copyWith(sortMode: value);
    notifyListeners();
    await _save();
  }

  Future<void> setViewMode(String mode) async {
    if (config.viewMode == mode) return;
    config = config.copyWith(viewMode: mode == 'list' ? 'list' : 'grid');
    notifyListeners();
    await _save();
  }

  // ---------------------------------------------------------------------------
  // 配置与设置
  // ---------------------------------------------------------------------------

  Future<void> _save() async {
    try {
      await _configStore.save(config);
    } catch (_) {
      // 磁盘满或只读时不崩溃；界面状态仍然有效。
    }
  }

  void _putMetadata(String id, AppMetadata data) {
    final map = Map<String, AppMetadata>.from(config.metadata);
    map[id] = data;
    config = config.copyWith(metadata: map);
  }

  void _replaceEntry(AppImageEntry entry) {
    entries = <AppImageEntry>[
      for (final item in entries) item.id == entry.id ? entry : item,
    ];
  }

  void _removeEntry(String id) {
    entries = entries.where((entry) => entry.id != id).toList(growable: false);
  }

  void _emit(String message) {
    if (!_messages.isClosed) _messages.add(message);
  }

  Future<void> setThemeMode(String mode) async {
    final normalized = switch (mode) {
      'light' => 'light',
      'dark' => 'dark',
      _ => 'system',
    };
    if (config.themeMode == normalized) return;
    config = config.copyWith(themeMode: normalized);
    notifyListeners();
    await _save();
  }

  Future<void> setSeedColor(int color) async {
    if (config.seedColor == color) return;
    config = config.copyWith(seedColor: color);
    notifyListeners();
    await _save();
  }

  Future<void> setAutoIntegrate(bool value) async {
    if (config.autoIntegrate == value) return;
    config = config.copyWith(autoIntegrate: value);
    notifyListeners();
    await _save();
  }

  Future<void> setAutoCheckUpdates(bool value) async {
    if (config.autoCheckUpdates == value) return;
    config = config.copyWith(autoCheckUpdates: value);
    notifyListeners();
    await _save();
    if (value) unawaited(_autoCheckAfterStart());
  }

  Future<void> setAutoInstallUpdates(bool value) async {
    if (config.autoInstallUpdates == value) return;
    config = config.copyWith(autoInstallUpdates: value);
    notifyListeners();
    await _save();
  }

  static const Set<String> _blockedScanDirs = <String>{
    '/',
    '/proc',
    '/sys',
    '/dev',
    '/run',
    '/boot',
    '/etc',
    '/usr',
    '/var',
    '/bin',
    '/sbin',
    '/lib',
    '/lib64',
    '/tmp',
  };

  String _validateDirInput(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || !p.isAbsolute(trimmed)) {
      throw const AppManagerException('请选择一个绝对路径的文件夹');
    }
    final normalized = p.normalize(trimmed);
    if (_blockedScanDirs.contains(normalized)) {
      throw AppManagerException('为了安全与性能，请不要扫描系统目录：$normalized');
    }
    if (FileSystemEntity.typeSync(normalized, followLinks: false) != FileSystemEntityType.directory) {
      throw AppManagerException('文件夹不存在：$normalized');
    }
    return normalized;
  }

  Future<void> addScanDir(String rawDir) async {
    final normalized = _validateDirInput(rawDir);
    if (normalized == p.normalize(p.absolute(config.libraryDir))) return;
    if (config.extraScanDirs.contains(normalized)) return;
    config = config.copyWith(extraScanDirs: <String>[...config.extraScanDirs, normalized]);
    notifyListeners();
    await _save();
    await scan();
  }

  Future<void> removeScanDir(String dir) async {
    final normalized = p.normalize(p.absolute(dir));
    if (!config.extraScanDirs.contains(normalized)) return;
    config = config.copyWith(
      extraScanDirs: config.extraScanDirs.where((item) => item != normalized).toList(growable: false),
    );
    notifyListeners();
    await _save();
    await scan();
  }

  Future<void> setLibraryDir(String rawDir) async {
    final normalized = _validateDirInput(rawDir);
    if (normalized == p.normalize(p.absolute(config.libraryDir))) return;
    await Directory(normalized).create(recursive: true);
    config = config.copyWith(libraryDir: normalized);
    notifyListeners();
    await _save();
    await scan();
  }

  /// 清除某个条目的元数据缓存并重新解析（例如安装 squashfs-tools 之后）。
  Future<void> refreshMetadata(String id) async {
    try {
      final cacheFile = File(env.metaCachePath(id));
      if (await cacheFile.exists()) await cacheFile.delete();
    } catch (_) {}
    await scan(silent: true);
  }

  Future<void> restoreHidden() async {
    if (config.ignoredPaths.isEmpty) return;
    config = config.copyWith(ignoredPaths: const <String>[]);
    notifyListeners();
    await _save();
    await scan();
  }

  // ---------------------------------------------------------------------------
  // 应用操作
  // ---------------------------------------------------------------------------

  Future<bool> toggleFavorite(String id) async {
    final entry = entryById(id);
    if (entry == null) return false;
    final next = !entry.favorite;
    _putMetadata(id, _metaFor(id).copyWith(favorite: next));
    _replaceEntry(entry.copyWith(favorite: next));
    notifyListeners();
    await _save();
    return next;
  }

  AppMetadata _metaFor(String id) => config.metadataFor(id);

  Future<void> fixPermissions(String id) async {
    final entry = entryById(id);
    if (entry == null) throw const AppManagerException('应用不存在或已被移除');
    if (FileSystemEntity.typeSync(entry.path, followLinks: false) != FileSystemEntityType.file) {
      throw const AppManagerException('AppImage 文件不存在');
    }
    final chmod = env.resolveOnPath('chmod') ?? '/bin/chmod';
    ProcessResult result;
    try {
      result = await Process.run(chmod, <String>['+x', entry.path]);
    } on ProcessException {
      throw const AppManagerException('无法调用 chmod 修复权限');
    }
    if (result.exitCode != 0) {
      throw const AppManagerException('修复执行权限失败，请检查文件是否位于只读挂载点');
    }
    final current = entryById(id);
    if (current != null) {
      _replaceEntry(current.copyWith(isExecutable: true));
      notifyListeners();
      _emit('已为 ${current.name} 添加执行权限');
    }
  }

  Future<void> launch(String id) async {
    final entry = entryById(id);
    if (entry == null) throw const AppManagerException('应用不存在或已被移除');
    if (!entry.isExecutable) {
      throw const AppManagerException('缺少执行权限，请先修复权限');
    }
    await launcher.launch(entry);
    final current = entryById(id);
    if (current != null) {
      final now = DateTime.now().millisecondsSinceEpoch;
      _putMetadata(id, _metaFor(id).copyWith(launchCount: current.launchCount + 1, lastLaunchedAtMs: now));
      _replaceEntry(current.copyWith(launchCount: current.launchCount + 1, lastLaunchedAtMs: now));
      notifyListeners();
      await _save();
    }
  }

  Future<void> integrate(String id) async {
    final entry = entryById(id);
    if (entry == null) throw const AppManagerException('应用不存在或已被移除');
    final desktopPath = await integrator.integrate(entry);
    final current = entryById(id);
    if (current != null) {
      _replaceEntry(current.copyWith(integrated: true, desktopFilePath: desktopPath));
      notifyListeners();
    }
  }

  Future<void> removeIntegration(String id) async {
    final entry = entryById(id);
    if (entry == null) throw const AppManagerException('应用不存在或已被移除');
    await integrator.remove(id);
    final current = entryById(id);
    if (current != null) {
      _replaceEntry(current.copyWith(integrated: false));
      notifyListeners();
    }
  }

  Future<void> revealInFileManager(String id) async {
    final entry = entryById(id);
    if (entry == null) throw const AppManagerException('应用不存在或已被移除');
    final parent = p.dirname(entry.path);
    if (!await Directory(parent).exists()) {
      throw const AppManagerException('所在文件夹不存在');
    }
    await openWithSystem(parent);
  }

  Future<void> openWithSystem(String target) async {
    final xdgOpen = env.resolveOnPath('xdg-open');
    String? tool;
    List<String> args = <String>[];
    if (xdgOpen != null) {
      tool = xdgOpen;
      args = <String>[target];
    } else {
      final gio = env.resolveGio();
      if (gio.contains('/') ? File(gio).existsSync() : env.resolveOnPath(gio) != null) {
        tool = gio;
        args = <String>['open', target];
      }
    }
    if (tool == null) {
      throw const AppManagerException('未找到 xdg-open 或 gio，无法打开文件夹');
    }
    try {
      await Process.start(tool, args, mode: ProcessStartMode.detached);
    } on ProcessException catch (e) {
      throw AppManagerException('无法打开文件夹：${e.message}');
    }
  }

  /// 仅从管理器列表隐藏，不移动文件；可在设置中恢复。
  Future<void> hideEntry(String id) async {
    final entry = entryById(id);
    if (entry == null) return;
    if (entry.integrated) {
      try {
        await integrator.remove(id);
      } catch (_) {}
    }
    _removeEntry(id);
    if (!config.ignoredPaths.contains(entry.path)) {
      config = config.copyWith(ignoredPaths: <String>[...config.ignoredPaths, entry.path]);
    }
    notifyListeners();
    await _save();
  }

  Future<void> trashEntry(String id) async {
    final entry = entryById(id);
    if (entry == null) throw const AppManagerException('应用不存在或已被移除');
    final result = await trashService.moveToTrash(entry.path);
    if (!result.success) {
      throw AppManagerException(result.message ?? '移至回收站失败');
    }
    if (entry.integrated) {
      try {
        await integrator.remove(id);
      } catch (_) {}
    }
    _removeEntry(id);
    _updateRuntime.remove(id);
    notifyListeners();
    await _save();
  }

  // ---------------------------------------------------------------------------
  // 导入
  // ---------------------------------------------------------------------------

  Future<ImportSummary> importPaths(List<String> rawPaths) async {
    if (isImporting) throw const AppManagerException('正在导入其他应用，请稍候');
    final paths = <String>[];
    final seen = <String>{};
    for (final raw in rawPaths) {
      final normalized = p.normalize(p.absolute(raw.trim()));
      if (raw.trim().isEmpty) continue;
      if (seen.add(normalized)) paths.add(normalized);
    }
    final imported = <String>[];
    final skipped = <String>[];
    final failed = <String>[];
    final newlyAdded = <String>[];
    final libraryDir = p.normalize(p.absolute(config.libraryDir));
    final total = paths.length;

    await Directory(libraryDir).create(recursive: true);
    final newlyIgnored = <String>{};

    for (int i = 0; i < paths.length; i++) {
      final source = paths[i];
      final type = FileSystemEntity.typeSync(source, followLinks: false);
      if (type != FileSystemEntityType.file) {
        skipped.add(p.basename(source));
        continue;
      }
      final baseName = p.basename(source);
      final probe = probeElfFile(source);
      final isAppImage = baseName.toLowerCase().endsWith('.appimage') || probe.isAppImage;
      if (!isAppImage) {
        skipped.add(baseName);
        continue;
      }
      if (pathIsSameOrInside(source, libraryDir)) {
        newlyIgnored.add(source);
        imported.add(source);
        if (!entries.any((e) => e.path == source) && !newlyAdded.contains(source)) newlyAdded.add(source);
        continue;
      }
      try {
        final target = await _uniqueTargetPath(libraryDir, baseName);
        final sourceFile = File(source);
        final totalBytes = await sourceFile.length();
        int copied = 0;
        final watch = Stopwatch()..start();
        int lastNotify = 0;
        importProgress = ImportProgress(
          fileName: baseName,
          index: i + 1,
          total: total,
          copiedBytes: 0,
          totalBytes: totalBytes,
        );
        notifyListeners();
        final sink = File(target).openWrite();
        try {
          await for (final chunk in sourceFile.openRead()) {
            sink.add(chunk);
            copied += chunk.length;
            final elapsed = watch.elapsedMilliseconds;
            if (elapsed - lastNotify >= 90 || copied >= totalBytes) {
              lastNotify = elapsed;
              importProgress = ImportProgress(
                fileName: baseName,
                index: i + 1,
                total: total,
                copiedBytes: copied,
                totalBytes: totalBytes,
              );
              notifyListeners();
            }
          }
          await sink.flush();
          await sink.close();
        } catch (e) {
          try {
            await sink.close();
          } catch (_) {}
          try {
            final broken = File(target);
            if (await broken.exists()) await broken.delete();
          } catch (_) {}
          rethrow;
        }
        final chmod = env.resolveOnPath('chmod') ?? '/bin/chmod';
        try {
          await Process.run(chmod, <String>['755', target]);
        } catch (_) {}
        newlyIgnored.add(target);
        imported.add(target);
        newlyAdded.add(target);
      } catch (e) {
        failed.add('$baseName：$e');
      }
    }

    if (newlyIgnored.isNotEmpty) {
      config = config.copyWith(
        ignoredPaths: config.ignoredPaths.where((path) => !newlyIgnored.contains(path)).toList(growable: false),
      );
    }
    importProgress = null;
    notifyListeners();
    if (imported.isNotEmpty) {
      await scan();
    }
    int integratedCount = 0;
    if (config.autoIntegrate && newlyAdded.isNotEmpty) {
      for (final path in newlyAdded) {
        AppImageEntry? entry;
        for (final candidate in entries) {
          if (candidate.path == path) {
            entry = candidate;
            break;
          }
        }
        if (entry == null) continue;
        if (entry.integrated) {
          integratedCount++;
          continue;
        }
        try {
          final desktop = await integrator.integrate(entry);
          final current = entryById(entry.id);
          if (current != null) _replaceEntry(current.copyWith(integrated: true, desktopFilePath: desktop));
          integratedCount++;
        } catch (_) {
          // 单个应用集成失败不影响导入结果。
        }
      }
      notifyListeners();
    }
    await _save();
    return ImportSummary(
      importedPaths: imported,
      skipped: skipped,
      failed: failed,
      integratedCount: integratedCount,
    );
  }

  Future<String> _uniqueTargetPath(String dir, String baseName) async {
    final ext = p.extension(baseName);
    final stem = p.basenameWithoutExtension(baseName);
    String candidate = p.join(dir, baseName);
    int counter = 1;
    while (await FileSystemEntity.type(candidate, followLinks: false) != FileSystemEntityType.notFound) {
      counter++;
      candidate = p.join(dir, '$stem-$counter$ext');
      if (counter > 9999) throw const AppManagerException('无法生成唯一的文件名');
    }
    return p.normalize(candidate);
  }

  // ---------------------------------------------------------------------------
  // 更新
  // ---------------------------------------------------------------------------

  Future<void> setUpdateFeedUrl(String id, String? url) async {
    final entry = entryById(id);
    if (entry == null) throw const AppManagerException('应用不存在或已被移除');
    final cleaned = (url ?? '').trim();
    String? normalized;
    if (cleaned.isNotEmpty) {
      final uri = Uri.tryParse(cleaned);
      if (uri == null) throw const AppManagerException('更新清单地址无效');
      if (!updateService.transport.isAllowedUri(uri)) {
        throw const AppManagerException('更新清单必须使用 HTTPS（调试模式仅允许本机回环地址 HTTP）');
      }
      normalized = uri.toString();
    }
    _putMetadata(
      id,
      _metaFor(id).copyWith(
        updateFeedUrl: normalized,
        clearUpdateFeedUrl: normalized == null,
        clearUpdate: true,
      ),
    );
    _replaceEntry(entry.copyWith(updateFeedUrl: normalized, update: null));
    notifyListeners();
    await _save();
  }

  Future<UpdateSnapshot?> checkUpdate(String id, {bool silent = false}) async {
    final entry = entryById(id);
    if (entry == null) return null;
    if (_updateRuntime.containsKey(id)) return entry.update;
    final source = resolveUpdateSource(entry);
    if (source == null) {
      if (silent) return null;
      final snapshot = UpdateSnapshot.error(
        checkedAtMs: DateTime.now().millisecondsSinceEpoch,
        error: (entry.updateInfo?.trim().isNotEmpty ?? false)
            ? '无法识别内置更新信息格式，请配置 JSON 更新清单'
            : '未配置更新源',
      );
      _storeSnapshot(id, snapshot);
      await _save();
      return snapshot;
    }
    _updateRuntime[id] = const UpdateRuntimeState(phase: UpdatePhase.checking);
    notifyListeners();
    UpdateSnapshot snapshot;
    try {
      snapshot = await updateService.checkForUpdate(entry, source: source);
    } catch (e) {
      snapshot = UpdateSnapshot.error(
        checkedAtMs: DateTime.now().millisecondsSinceEpoch,
        error: _errorText(e),
      );
    }
    _updateRuntime.remove(id);
    if (entryById(id) != null) {
      _storeSnapshot(id, snapshot);
      await _save();
    }
    notifyListeners();
    return snapshot;
  }

  void _storeSnapshot(String id, UpdateSnapshot snapshot) {
    _putMetadata(id, _metaFor(id).copyWith(update: snapshot));
    final current = entryById(id);
    if (current != null) _replaceEntry(current.copyWith(update: snapshot));
  }

  Future<void> checkAllUpdates({bool silent = false}) async {
    if (_checkingAll) return;
    _checkingAll = true;
    notifyListeners();
    int checked = 0;
    int available = 0;
    int failed = 0;
    final toInstall = <String>[];
    try {
      final targets = entries.where((e) => resolveUpdateSource(e) != null).toList(growable: false);
      if (targets.isEmpty) {
        if (!silent) {
          _emit('还没有应用配置更新源。在应用详情中设置 JSON 更新清单，或导入带内置更新信息的 AppImage。');
        }
        return;
      }
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      for (final entry in targets) {
        if (entryById(entry.id) == null) continue;
        if (_updateRuntime.containsKey(entry.id)) continue;
        if (silent) {
          final last = entry.update?.checkedAtMs;
          if (last != null && entry.update != null && nowMs - last < const Duration(hours: 6).inMilliseconds) {
            continue;
          }
        }
        final snapshot = await checkUpdate(entry.id, silent: true);
        if (snapshot == null) continue;
        checked++;
        if (snapshot.isAvailable) {
          available++;
          toInstall.add(entry.id);
        } else if (snapshot.isError) {
          failed++;
        }
      }
      if (config.autoInstallUpdates && toInstall.isNotEmpty) {
        for (final id in toInstall) {
          if (entryById(id) == null) continue;
          try {
            await installUpdate(id, auto: true);
          } on AppManagerException catch (e) {
            _emit('自动更新失败：${e.message}');
          }
        }
      }
      if (!silent) {
        if (checked == 0) {
          _emit('所有配置了更新源的应用都已是最新状态。');
        } else if (available == 0) {
          _emit(failed > 0 ? '已检查 $checked 个更新源，其中 $failed 个检查失败。' : '已检查 $checked 个更新源，全部为最新版本。');
        } else if (!config.autoInstallUpdates) {
          _emit('已检查 $checked 个更新源，发现 $available 个可用更新。');
        }
      } else if (available > 0 && !config.autoInstallUpdates) {
        _emit('发现 $available 个可用更新');
      }
    } finally {
      _checkingAll = false;
      notifyListeners();
    }
  }

  Future<void> installUpdate(String id, {bool auto = false}) async {
    final entry = entryById(id);
    if (entry == null) throw const AppManagerException('应用不存在或已被移除');
    if (_updateRuntime.containsKey(id)) return;
    final snapshot = _metaFor(id).update ?? entry.update;
    if (snapshot == null || !snapshot.isAvailable) {
      throw const AppManagerException('没有可安装的更新，请先检查更新');
    }
    final wasIntegrated = entry.integrated;
    _updateRuntime[id] = const UpdateRuntimeState(phase: UpdatePhase.downloading, progress: 0);
    notifyListeners();
    try {
      await updateService.installUpdate(
        entry,
        snapshot,
        onProgress: (phase, progress) {
          _updateRuntime[id] = UpdateRuntimeState(
            phase: phase == 'installing' || phase == 'done' ? UpdatePhase.installing : UpdatePhase.downloading,
            progress: progress,
          );
          notifyListeners();
        },
      );
    } on AppManagerException {
      _updateRuntime.remove(id);
      notifyListeners();
      rethrow;
    } catch (e) {
      _updateRuntime.remove(id);
      notifyListeners();
      throw AppManagerException(_errorText(e));
    }

    _updateRuntime.remove(id);
    _putMetadata(id, _metaFor(id).copyWith(clearUpdate: true));
    await _save();
    notifyListeners();

    await scan(silent: true);
    final updated = entryById(id);
    if (updated != null) {
      if (wasIntegrated) {
        try {
          final desktop = await integrator.integrate(updated);
          _replaceEntry(updated.copyWith(integrated: true, desktopFilePath: desktop));
        } catch (_) {}
      }
      notifyListeners();
      if (auto) {
        final version = snapshot.latestVersion;
        _emit('已自动更新 ${updated.name}${version == null || version.isEmpty ? '' : ' 到 $version'}');
      }
    }
  }

  String _errorText(Object error) {
    if (error is AppManagerException) return error.message;
    return error.toString();
  }

  @override
  void dispose() {
    _messages.close();
    super.dispose();
  }
}
