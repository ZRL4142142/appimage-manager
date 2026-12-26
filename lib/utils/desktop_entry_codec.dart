/// 解析与生成 .desktop 文件。所有来自 AppImage 的字段均被视为不可信输入。
class DesktopEntryData {
  DesktopEntryData({
    required this.names,
    required this.comments,
    this.icon,
    this.version,
    this.categories = const <String>[],
    this.terminal = false,
    this.updateInformation,
  });

  /// key 为语言代码（默认项为空字符串），value 为已反转义的文本。
  final Map<String, String> names;
  final Map<String, String> comments;
  final String? icon;
  final String? version;
  final List<String> categories;
  final bool terminal;
  final String? updateInformation;

  static String? pickLocalized(Map<String, String> values, String localeCode) {
    if (values.isEmpty) return null;
    final normalized = localeCode.trim().replaceAll('-', '_');
    final parts = normalized.split('_');
    final lang = parts.isNotEmpty ? parts.first : '';
    final candidates = <String>[
      if (normalized.isNotEmpty) normalized,
      if (normalized.contains('.')) normalized.split('.').first,
      if (lang.isNotEmpty) lang,
      '',
    ];
    for (final key in candidates) {
      final v = values[key];
      if (v != null && v.trim().isNotEmpty) return v.trim();
    }
    for (final v in values.values) {
      if (v.trim().isNotEmpty) return v.trim();
    }
    return null;
  }

  String localizedName(String localeCode, {String? fallback}) {
    return pickLocalized(names, localeCode) ?? fallback ?? '未命名应用';
  }

  String? localizedComment(String localeCode) {
    return pickLocalized(comments, localeCode);
  }
}

const int _maxDesktopBytes = 262144;

String _unescapeDesktopValue(String input) {
  final out = StringBuffer();
  for (int i = 0; i < input.length; i++) {
    final ch = input[i];
    if (ch != '\\' || i + 1 >= input.length) {
      out.write(ch);
      continue;
    }
    final next = input[++i];
    switch (next) {
      case 's':
        out.write(' ');
      case 'n':
        out.write('\n');
      case 't':
        out.write('\t');
      case 'r':
        out.write('\r');
      case '\\':
        out.write('\\');
      default:
        out.write(next);
    }
  }
  return out.toString();
}

/// 解析 desktop 文件；无法得到有效 Name 时返回 null。
DesktopEntryData? parseDesktopEntry(String content) {
  final capped = content.length > _maxDesktopBytes ? content.substring(0, _maxDesktopBytes) : content;
  final names = <String, String>{};
  final comments = <String, String>{};
  String? icon;
  String? version;
  String? updateInfo;
  List<String> categories = const <String>[];
  bool terminal = false;
  bool inDesktopEntry = false;
  bool sawDesktopEntry = false;

  for (final rawLine in capped.split(RegExp(r'\r?\n'))) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    if (line.startsWith('[') && line.endsWith(']')) {
      inDesktopEntry = line == '[Desktop Entry]';
      if (inDesktopEntry) sawDesktopEntry = true;
      continue;
    }
    if (!inDesktopEntry) continue;
    final eq = line.indexOf('=');
    if (eq <= 0) continue;
    final key = line.substring(0, eq).trim();
    final value = _unescapeDesktopValue(line.substring(eq + 1).trim());
    final nameMatch = RegExp(r'^Name(?:\[([^\]]+)\])?$').firstMatch(key);
    if (nameMatch != null) {
      if (names.length < 32) names[nameMatch.group(1) ?? ''] = _clean(value, 128);
      continue;
    }
    final commentMatch = RegExp(r'^Comment(?:\[([^\]]+)\])?$').firstMatch(key);
    if (commentMatch != null) {
      if (comments.length < 32) comments[commentMatch.group(1) ?? ''] = _clean(value, 400);
      continue;
    }
    switch (key) {
      case 'Icon':
        icon = _clean(value, 256);
      case 'X-AppImage-Version':
        version = _clean(value, 64);
      case 'Categories':
        categories = value
            .split(';')
            .map((e) => e.trim())
            .where((e) => RegExp(r'^[A-Za-z0-9+\-]{1,40}$').hasMatch(e))
            .take(8)
            .toList(growable: false);
      case 'Terminal':
        terminal = value.trim().toLowerCase() == 'true';
      case 'X-AppImage-UpdateInformation':
        final cleaned = _clean(value, 1024);
        if (cleaned.isNotEmpty) updateInfo = cleaned;
    }
  }
  if (!sawDesktopEntry || names.isEmpty) return null;
  final hasDefault = names['']?.isNotEmpty ?? false;
  if (!hasDefault && names.values.every((v) => v.isEmpty)) return null;
  return DesktopEntryData(
    names: names,
    comments: comments,
    icon: icon == null || icon.isEmpty ? null : icon,
    version: version == null || version.isEmpty ? null : version,
    categories: categories,
    terminal: terminal,
    updateInformation: updateInfo,
  );
}

String _clean(String value, int maxLength) {
  final cleaned = value.replaceAll(RegExp(r'[\x00-\x1F\x7F]+'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  return cleaned.length > maxLength ? cleaned.substring(0, maxLength).trim() : cleaned;
}

/// 生成 desktop 字段值的单行安全文本。
String sanitizeDesktopValue(String raw, {int maxLength = 200}) => _clean(raw, maxLength);

/// 对 desktop 字符串值做转义（\\、换行）。
String escapeDesktopString(String value) {
  return value.replaceAll('\\', '\\\\').replaceAll('\n', '\\n').replaceAll('\r', '');
}

/// 按 Freedesktop Exec 规则引用一个参数（始终加双引号）。
String quoteDesktopExec(String rawPath) {
  final percentEscaped = rawPath.replaceAll('%', '%%');
  final escaped = percentEscaped
      .replaceAll('\\', '\\\\')
      .replaceAll('"', '\\"')
      .replaceAll('`', '\\`')
      .replaceAll('\$', '\\\$');
  return '"$escaped"';
}

List<String> sanitizeDesktopCategories(List<String> raw) {
  final seen = <String>{};
  final out = <String>[];
  for (final item in raw) {
    final c = item.trim();
    if (RegExp(r'^[A-Za-z0-9+\-]{1,40}$').hasMatch(c) && seen.add(c)) out.add(c);
    if (out.length >= 8) break;
  }
  if (out.isEmpty) out.add('Utility');
  return out;
}

class DesktopEntrySpec {
  const DesktopEntrySpec({
    required this.name,
    required this.execPath,
    required this.iconPath,
    required this.managerId,
    this.comment,
    this.version,
    this.categories = const <String>[],
    this.terminal = false,
  });

  final String name;
  final String? comment;
  final String execPath;
  final String iconPath;
  final String managerId;
  final String? version;
  final List<String> categories;
  final bool terminal;
}

/// 生成由管理器拥有的 desktop 文件；Exec 永远只指向 AppImage 自身路径。
String buildDesktopEntry(DesktopEntrySpec spec) {
  final name = sanitizeDesktopValue(spec.name, maxLength: 128);
  final safeName = name.isEmpty ? 'AppImage' : name;
  final comment = sanitizeDesktopValue(spec.comment ?? '', maxLength: 400);
  final version = sanitizeDesktopValue(spec.version ?? '', maxLength: 64);
  final safeExecPath = spec.execPath.replaceAll(RegExp(r'[\r\n]'), '');
  final safeIcon = spec.iconPath.replaceAll(RegExp(r'[\r\n]'), '');
  final workingDir = sanitizeDesktopValue(
    safeExecPath.contains('/') ? safeExecPath.substring(0, safeExecPath.lastIndexOf('/')) : '',
    maxLength: 1024,
  );
  final categories = sanitizeDesktopCategories(spec.categories);
  final lines = <String>[
    '[Desktop Entry]',
    'Type=Application',
    'Version=1.0',
    'Name=${escapeDesktopString(safeName)}',
    if (comment.isNotEmpty) 'Comment=${escapeDesktopString(comment)}',
    'Exec=${quoteDesktopExec(safeExecPath)}${spec.terminal ? '' : ' %U'}',
    'Icon=${escapeDesktopString(safeIcon)}',
    'Terminal=${spec.terminal ? 'true' : 'false'}',
    'Categories=${categories.join(';')};',
    if (workingDir.isNotEmpty && workingDir.startsWith('/')) 'Path=${escapeDesktopString(workingDir)}',
    if (version.isNotEmpty) 'X-AppImage-Version=${escapeDesktopString(version)}',
    'X-AppImage-Manager-Id=${escapeDesktopString(spec.managerId)}',
    'X-AppImage-Manager-Path=${escapeDesktopString(safeExecPath)}',
    '',
  ];
  return lines.join('\n');
}
