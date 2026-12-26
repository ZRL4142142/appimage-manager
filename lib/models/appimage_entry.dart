import 'update_models.dart';

const Object _notProvided = Object();

/// 一个被管理器发现的 AppImage 条目（由文件与元数据缓存组合而成）。
class AppImageEntry {
  const AppImageEntry({
    required this.id,
    required this.path,
    required this.fileName,
    required this.name,
    required this.arch,
    required this.appImageType,
    required this.sizeBytes,
    required this.modifiedAt,
    required this.isExecutable,
    required this.inLibrary,
    required this.integrated,
    this.terminal = false,
    this.comment,
    this.version,
    this.categories = const <String>[],
    this.iconPath,
    this.metadataWarning,
    this.updateInfo,
    this.desktopFilePath,
    this.favorite = false,
    this.addedAt,
    this.lastLaunchedAt,
    this.launchCount = 0,
    this.updateFeedUrl,
    this.update,
  });

  final String id;
  final String path;
  final String fileName;
  final String name;
  final String? comment;
  final String? version;
  final List<String> categories;
  final String arch;
  final String appImageType;
  final int sizeBytes;
  final DateTime modifiedAt;
  final bool isExecutable;

  /// 文件是否位于受管应用库目录中。
  final bool inLibrary;
  final bool integrated;
  final bool terminal;
  final String? iconPath;
  final String? metadataWarning;

  /// AppImage 内置更新信息（ELF .upd_info 或 desktop 字段）。
  final String? updateInfo;
  final String? desktopFilePath;
  final bool favorite;
  final DateTime? addedAt;
  final DateTime? lastLaunchedAt;
  final int launchCount;
  final String? updateFeedUrl;
  final UpdateSnapshot? update;

  bool get needsAttention => !isExecutable;
  bool get hasUpdate => update?.isAvailable ?? false;

  /// 是否配置了更新来源（自定义清单或内置更新信息）。
  bool get hasUpdateSource =>
      (updateFeedUrl != null && updateFeedUrl!.isNotEmpty) ||
      (updateInfo != null && updateInfo!.isNotEmpty);

  String get updateSourceLabel {
    if (updateFeedUrl != null && updateFeedUrl!.isNotEmpty) return 'JSON 清单';
    final info = updateInfo?.trim() ?? '';
    if (info.startsWith('gh-releases-zsync|')) return 'GitHub Releases';
    if (info.startsWith('zsync|')) return 'Zsync';
    if (info.isNotEmpty) return '内置更新信息';
    return '未配置';
  }

  String get updateVersionLabel {
    final v = update?.latestVersion?.trim();
    if (v == null || v.isEmpty) return '新版本';
    return v.toLowerCase().startsWith('v') ? v : 'v$v';
  }

  AppImageEntry copyWith({
    String? name,
    String? fileName,
    String? arch,
    String? appImageType,
    int? sizeBytes,
    DateTime? modifiedAt,
    bool? isExecutable,
    bool? inLibrary,
    bool? integrated,
    bool? terminal,
    List<String>? categories,
    bool? favorite,
    int? launchCount,
    int? addedAtMs,
    int? lastLaunchedAtMs,
    Object? comment = _notProvided,
    Object? version = _notProvided,
    Object? iconPath = _notProvided,
    Object? metadataWarning = _notProvided,
    Object? updateInfo = _notProvided,
    Object? desktopFilePath = _notProvided,
    Object? updateFeedUrl = _notProvided,
    Object? update = _notProvided,
    int? clearTimestamps,
  }) {
    return AppImageEntry(
      id: id,
      path: path,
      fileName: fileName ?? this.fileName,
      name: name ?? this.name,
      arch: arch ?? this.arch,
      appImageType: appImageType ?? this.appImageType,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      modifiedAt: modifiedAt ?? this.modifiedAt,
      isExecutable: isExecutable ?? this.isExecutable,
      inLibrary: inLibrary ?? this.inLibrary,
      integrated: integrated ?? this.integrated,
      terminal: terminal ?? this.terminal,
      categories: categories ?? this.categories,
      favorite: favorite ?? this.favorite,
      launchCount: launchCount ?? this.launchCount,
      addedAt: addedAtMs == null ? addedAt : DateTime.fromMillisecondsSinceEpoch(addedAtMs),
      lastLaunchedAt: lastLaunchedAtMs == null
          ? lastLaunchedAt
          : DateTime.fromMillisecondsSinceEpoch(lastLaunchedAtMs),
      comment: identical(comment, _notProvided) ? this.comment : comment as String?,
      version: identical(version, _notProvided) ? this.version : version as String?,
      iconPath: identical(iconPath, _notProvided) ? this.iconPath : iconPath as String?,
      metadataWarning: identical(metadataWarning, _notProvided)
          ? this.metadataWarning
          : metadataWarning as String?,
      updateInfo: identical(updateInfo, _notProvided) ? this.updateInfo : updateInfo as String?,
      desktopFilePath: identical(desktopFilePath, _notProvided)
          ? this.desktopFilePath
          : desktopFilePath as String?,
      updateFeedUrl: identical(updateFeedUrl, _notProvided)
          ? this.updateFeedUrl
          : updateFeedUrl as String?,
      update: identical(update, _notProvided) ? this.update : update as UpdateSnapshot?,
    );
  }
}
