import 'dart:io';

import 'package:path/path.dart' as p;

/// 应用的路径与运行环境。所有写入都被限制在用户目录内。
class AppEnvironment {
  AppEnvironment({
    required this.home,
    required this.configDir,
    required this.dataDir,
    required this.cacheDir,
    required this.libraryDir,
    required this.applicationsDir,
    required this.iconsDir,
    required this.defaultExtraDirs,
    required this.localeCode,
    this.allowInsecureUpdates = false,
    this.overrideEnvironment,
  });

  final String home;
  final String configDir;
  final String dataDir;
  final String cacheDir;
  final String libraryDir;
  final String applicationsDir;

  /// 集成到应用菜单时复制的图标目录（不随缓存清理而失效）。
  final String iconsDir;
  final List<String> defaultExtraDirs;
  final String localeCode;

  /// 仅用于本机调试/测试：允许对回环地址使用 HTTP 更新源。
  final bool allowInsecureUpdates;

  /// 测试时可注入的环境变量，覆盖 Platform.environment。
  final Map<String, String>? overrideEnvironment;

  String get configFilePath => p.join(configDir, 'config.json');
  String get metaCacheDir => p.join(cacheDir, 'metadata');
  String get iconCacheDir => p.join(cacheDir, 'icons');

  String metaCachePath(String id) => p.join(metaCacheDir, '$id.json');
  String iconCachePath(String id, String ext) => p.join(iconCacheDir, '$id.$ext');
  String integratedIconPath(String id, String ext) => p.join(iconsDir, '$id.$ext');

  factory AppEnvironment.detect() {
    final env = Platform.environment;
    final rawHome = env['HOME'];
    final home = (rawHome != null && rawHome.startsWith('/'))
        ? rawHome
        : (env['USER'] != null ? '/home/${env['USER']}' : Directory.current.path);
    String xdg(String key, String fallback) {
      final v = env[key];
      return (v != null && v.startsWith('/')) ? p.normalize(v) : fallback;
    }

    final configHome = xdg('XDG_CONFIG_HOME', p.join(home, '.config'));
    final dataHome = xdg('XDG_DATA_HOME', p.join(home, '.local', 'share'));
    final cacheHome = xdg('XDG_CACHE_HOME', p.join(home, '.cache'));
    final dataDir = p.join(dataHome, 'appimage-manager');
    final extra = <String>[];
    for (final name in const <String>['Downloads', 'AppImages']) {
      final dir = p.normalize(p.join(home, name));
      if (Directory(dir).existsSync()) extra.add(dir);
    }
    return AppEnvironment(
      home: home,
      configDir: p.join(configHome, 'appimage-manager'),
      dataDir: dataDir,
      cacheDir: p.join(cacheHome, 'appimage-manager'),
      libraryDir: p.normalize(p.join(home, 'Applications')),
      applicationsDir: p.join(dataHome, 'applications'),
      iconsDir: p.join(dataDir, 'icons'),
      defaultExtraDirs: extra,
      localeCode: _localeFromRaw(env['LC_ALL'] ?? env['LC_MESSAGES'] ?? env['LANG'] ?? ''),
      allowInsecureUpdates: env['APPIMAGE_MANAGER_ALLOW_INSECURE_UPDATES'] == '1',
    );
  }

  /// 独立临时目录环境，供测试使用。
  factory AppEnvironment.forTesting({
    required String root,
    String localeCode = 'zh_CN',
    bool allowInsecureUpdates = true,
  }) {
    final home = p.join(root, 'home');
    final configHome = p.join(root, 'config');
    final dataHome = p.join(root, 'data');
    final cacheHome = p.join(root, 'cache');
    return AppEnvironment(
      home: home,
      configDir: p.join(configHome, 'appimage-manager'),
      dataDir: p.join(dataHome, 'appimage-manager'),
      cacheDir: p.join(cacheHome, 'appimage-manager'),
      libraryDir: p.join(home, 'Applications'),
      applicationsDir: p.join(dataHome, 'applications'),
      iconsDir: p.join(dataHome, 'appimage-manager', 'icons'),
      defaultExtraDirs: <String>[p.join(home, 'Downloads')],
      localeCode: localeCode,
      allowInsecureUpdates: allowInsecureUpdates,
    );
  }

  Map<String, String> get processEnvironment => overrideEnvironment ?? Platform.environment;

  /// 优先使用 AppImage 内随包携带的可信工具，其次是系统固定路径，最后才回退到 PATH。
  String resolveTool(String name, {List<String> preferred = const <String>[]}) {
    final env = processEnvironment;
    final overrideKey = 'APPIMAGE_MANAGER_${name.toUpperCase().replaceAll('-', '_')}';
    final override = env[overrideKey];
    if (override != null && override.startsWith('/') && File(override).existsSync()) {
      return override;
    }
    final candidates = <String>[];
    final appDir = env['APPDIR'];
    if (appDir != null && appDir.isNotEmpty) {
      candidates.add(p.join(appDir, 'usr', 'bin', name));
    }
    candidates.addAll(preferred);
    candidates.addAll(<String>['/usr/bin/$name', '/usr/local/bin/$name', '/bin/$name']);
    for (final candidate in candidates) {
      if (File(candidate).existsSync()) return candidate;
    }
    return name;
  }

  String resolveUnsquashfs() => resolveTool('unsquashfs');

  bool hasUnsquashfs() {
    final tool = resolveUnsquashfs();
    if (tool.contains('/')) return File(tool).existsSync();
    return _findOnPath(tool) != null;
  }

  String resolveGio() => resolveTool('gio');

  String? resolveOnPath(String name) => _findOnPath(name);

  String? _findOnPath(String name) {
    if (name.contains('/')) return File(name).existsSync() ? name : null;
    final paths = (processEnvironment['PATH'] ?? '/usr/local/bin:/usr/bin:/bin').split(':');
    for (final dir in paths) {
      if (dir.isEmpty) continue;
      final candidate = p.join(dir, name);
      if (File(candidate).existsSync()) return candidate;
    }
    return null;
  }
}

String _localeFromRaw(String raw) {
  var value = raw.trim();
  if (value.isEmpty || value == 'C' || value == 'POSIX') return '';
  final dot = value.indexOf('.');
  if (dot >= 0) value = value.substring(0, dot);
  final at = value.indexOf('@');
  if (at >= 0) value = value.substring(0, at);
  return value.replaceAll('-', '_');
}

bool pathIsSameOrInside(String path, String dir) {
  final a = p.normalize(p.absolute(path));
  final b = p.normalize(p.absolute(dir));
  return a == b || p.isWithin(b, a);
}
