import 'update_models.dart';

/// 每个 AppImage 对应的用户数据。
class AppMetadata {
  const AppMetadata({
    this.favorite = false,
    this.addedAtMs,
    this.lastLaunchedAtMs,
    this.launchCount = 0,
    this.updateFeedUrl,
    this.update,
  });

  final bool favorite;
  final int? addedAtMs;
  final int? lastLaunchedAtMs;
  final int launchCount;

  /// 自定义 JSON 更新清单地址；为空时回退到 AppImage 内置更新信息。
  final String? updateFeedUrl;
  final UpdateSnapshot? update;

  factory AppMetadata.fromJson(Map<String, dynamic> json) {
    final Object? rawUpdate = json['update'];
    return AppMetadata(
      favorite: json['favorite'] as bool? ?? false,
      addedAtMs: (json['added_at_ms'] as num?)?.toInt(),
      lastLaunchedAtMs: (json['last_launched_at_ms'] as num?)?.toInt(),
      launchCount: (json['launch_count'] as num?)?.toInt() ?? 0,
      updateFeedUrl: (json['update_feed_url'] as String?)?.trim().isEmpty ?? true
          ? null
          : (json['update_feed_url'] as String).trim(),
      update: rawUpdate is Map
          ? UpdateSnapshot.fromJson(Map<String, dynamic>.from(rawUpdate))
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (favorite) 'favorite': true,
      if (addedAtMs != null) 'added_at_ms': addedAtMs,
      if (lastLaunchedAtMs != null) 'last_launched_at_ms': lastLaunchedAtMs,
      if (launchCount > 0) 'launch_count': launchCount,
      if (updateFeedUrl != null && updateFeedUrl!.isNotEmpty) 'update_feed_url': updateFeedUrl,
      if (update != null) 'update': update!.toJson(),
    };
  }

  AppMetadata copyWith({
    bool? favorite,
    int? addedAtMs,
    int? lastLaunchedAtMs,
    int? launchCount,
    String? updateFeedUrl,
    bool clearUpdateFeedUrl = false,
    UpdateSnapshot? update,
    bool clearUpdate = false,
  }) {
    return AppMetadata(
      favorite: favorite ?? this.favorite,
      addedAtMs: addedAtMs ?? this.addedAtMs,
      lastLaunchedAtMs: lastLaunchedAtMs ?? this.lastLaunchedAtMs,
      launchCount: launchCount ?? this.launchCount,
      updateFeedUrl: clearUpdateFeedUrl ? null : (updateFeedUrl ?? this.updateFeedUrl),
      update: clearUpdate ? null : (update ?? this.update),
    );
  }
}

/// 应用配置，保存在 ~/.config/appimage-manager/config.json。
class AppConfig {
  const AppConfig({
    required this.libraryDir,
    required this.extraScanDirs,
    this.themeMode = 'system',
    this.seedColor = 0xFF4355D6,
    this.autoIntegrate = true,
    this.autoCheckUpdates = true,
    this.autoInstallUpdates = false,
    this.ignoredPaths = const <String>[],
    this.sortMode = 'name',
    this.viewMode = 'grid',
    this.metadata = const <String, AppMetadata>{},
  });

  final String themeMode; // system | light | dark
  final int seedColor; // ARGB
  final String libraryDir;
  final List<String> extraScanDirs;
  final bool autoIntegrate;
  final bool autoCheckUpdates;
  final bool autoInstallUpdates;
  final List<String> ignoredPaths;
  final String sortMode; // name | modified | size | lastLaunched
  final String viewMode; // grid | list
  final Map<String, AppMetadata> metadata;

  factory AppConfig.fromJson(
    Map<String, dynamic> json, {
    required String fallbackLibraryDir,
    required List<String> fallbackExtraDirs,
  }) {
    final rawMeta = json['metadata'];
    final meta = <String, AppMetadata>{};
    if (rawMeta is Map) {
      rawMeta.forEach((key, value) {
        if (value is Map) {
          meta[key.toString()] = AppMetadata.fromJson(Map<String, dynamic>.from(value));
        }
      });
    }
    final library = (json['library_dir'] as String?)?.trim();
    final rawExtra = json['extra_scan_dirs'];
    return AppConfig(
      themeMode: switch (json['theme_mode']) {
        'light' => 'light',
        'dark' => 'dark',
        _ => 'system',
      },
      seedColor: (json['seed_color'] as num?)?.toInt() ?? 0xFF4355D6,
      libraryDir: (library == null || library.isEmpty) ? fallbackLibraryDir : library,
      extraScanDirs: rawExtra is List
          ? rawExtra.whereType<String>().map((e) => e.trim()).where((e) => e.isNotEmpty).toSet().toList()
          : List<String>.from(fallbackExtraDirs),
      autoIntegrate: json['auto_integrate'] as bool? ?? true,
      autoCheckUpdates: json['auto_check_updates'] as bool? ?? true,
      autoInstallUpdates: json['auto_install_updates'] as bool? ?? false,
      ignoredPaths: (json['ignored_paths'] as List?)?.whereType<String>().toList() ?? const <String>[],
      sortMode: switch (json['sort_mode']) {
        'modified' => 'modified',
        'size' => 'size',
        'lastLaunched' => 'lastLaunched',
        _ => 'name',
      },
      viewMode: json['view_mode'] == 'list' ? 'list' : 'grid',
      metadata: meta,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'version': 1,
      'theme_mode': themeMode,
      'seed_color': seedColor,
      'library_dir': libraryDir,
      'extra_scan_dirs': extraScanDirs,
      'auto_integrate': autoIntegrate,
      'auto_check_updates': autoCheckUpdates,
      'auto_install_updates': autoInstallUpdates,
      'ignored_paths': ignoredPaths,
      'sort_mode': sortMode,
      'view_mode': viewMode,
      'metadata': metadata.map((key, value) => MapEntry<String, dynamic>(key, value.toJson())),
    };
  }

  AppMetadata metadataFor(String id) => metadata[id] ?? const AppMetadata();

  AppConfig copyWith({
    String? themeMode,
    int? seedColor,
    String? libraryDir,
    List<String>? extraScanDirs,
    bool? autoIntegrate,
    bool? autoCheckUpdates,
    bool? autoInstallUpdates,
    List<String>? ignoredPaths,
    String? sortMode,
    String? viewMode,
    Map<String, AppMetadata>? metadata,
  }) {
    return AppConfig(
      themeMode: themeMode ?? this.themeMode,
      seedColor: seedColor ?? this.seedColor,
      libraryDir: libraryDir ?? this.libraryDir,
      extraScanDirs: extraScanDirs ?? this.extraScanDirs,
      autoIntegrate: autoIntegrate ?? this.autoIntegrate,
      autoCheckUpdates: autoCheckUpdates ?? this.autoCheckUpdates,
      autoInstallUpdates: autoInstallUpdates ?? this.autoInstallUpdates,
      ignoredPaths: ignoredPaths ?? this.ignoredPaths,
      sortMode: sortMode ?? this.sortMode,
      viewMode: viewMode ?? this.viewMode,
      metadata: metadata ?? this.metadata,
    );
  }
}
