/// 用于选择默认图标的分类大类（纯 Dart，便于单元测试）。
enum AppGlyph { game, graphics, development, network, media, office, system, utility, education, science, other }

const Map<String, String> _categoryLabels = <String, String>{
  'AudioVideo': '影音',
  'Audio': '音频',
  'Video': '视频',
  'Graphics': '图形',
  'Development': '开发',
  'IDE': '开发',
  'Network': '网络',
  'Internet': '网络',
  'Chat': '聊天',
  'WebBrowser': '浏览器',
  'Office': '办公',
  'Game': '游戏',
  'Utility': '工具',
  'System': '系统',
  'Settings': '设置',
  'Education': '教育',
  'Science': '科学',
  'Finance': '金融',
  'Engineering': '工程',
  'FileManager': '文件管理',
  'TerminalEmulator': '终端',
  'TextEditor': '文本编辑',
  'Player': '播放器',
  'Recorder': '录制',
  'InstantMessaging': '通讯',
  'Email': '邮件',
  'Calendar': '日历',
  'Photography': '摄影',
  'Art': '艺术',
  'Security': '安全',
  'Archiving': '压缩',
  'Calculator': '计算器',
};

String categoryLabel(String raw) {
  final cleaned = raw.trim();
  if (cleaned.isEmpty) return '其他';
  return _categoryLabels[cleaned] ?? cleaned;
}

List<String> categoryLabels(List<String> raw, {int max = 2}) {
  final labels = <String>[];
  for (final item in raw) {
    final label = categoryLabel(item);
    if (label.isNotEmpty && !labels.contains(label)) labels.add(label);
    if (labels.length >= max) break;
  }
  return labels;
}

AppGlyph glyphForCategories(List<String> categories) {
  for (final raw in categories) {
    switch (raw.trim()) {
      case 'Game':
        return AppGlyph.game;
      case 'Graphics':
      case 'Photography':
      case 'Art':
        return AppGlyph.graphics;
      case 'Development':
      case 'IDE':
      case 'Engineering':
      case 'TextEditor':
        return AppGlyph.development;
      case 'Network':
      case 'Internet':
      case 'Chat':
      case 'WebBrowser':
      case 'Email':
      case 'InstantMessaging':
      case 'FileManager':
        return AppGlyph.network;
      case 'AudioVideo':
      case 'Audio':
      case 'Video':
      case 'Player':
      case 'Recorder':
        return AppGlyph.media;
      case 'Office':
      case 'Finance':
      case 'Calendar':
        return AppGlyph.office;
      case 'System':
      case 'Settings':
      case 'Security':
      case 'TerminalEmulator':
        return AppGlyph.system;
      case 'Education':
        return AppGlyph.education;
      case 'Science':
      case 'Calculator':
        return AppGlyph.science;
      case 'Utility':
      case 'Archiving':
        return AppGlyph.utility;
    }
  }
  return AppGlyph.other;
}

/// 计算显示用的简短副标题，如「图形 · v1.2.3」。
String entrySubtitle(List<String> categories, String? version) {
  final parts = <String>[];
  final labels = categoryLabels(categories, max: 1);
  if (labels.isNotEmpty) parts.add(labels.first);
  final v = version?.trim();
  if (v != null && v.isNotEmpty) {
    final label = v.length > 24 ? '${v.substring(0, 24)}…' : v;
    parts.add(label.toLowerCase().startsWith('v') ? label : 'v$label');
  }
  return parts.isEmpty ? 'AppImage 应用' : parts.join(' · ');
}
