/// 人类可读的字节数。
String formatBytes(int? bytes) {
  if (bytes == null) return '—';
  if (bytes < 0) return '—';
  if (bytes < 1024) return '$bytes B';
  const units = <String>['KB', 'MB', 'GB', 'TB'];
  double value = bytes / 1024;
  int unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final digits = value >= 100 ? 0 : (value >= 10 ? 1 : 2);
  return '${value.toStringAsFixed(digits)} ${units[unit]}';
}

String _two(int n) => n.toString().padLeft(2, '0');

/// 本地时间 yyyy-MM-dd HH:mm。
String formatDateTime(DateTime? dateTime) {
  if (dateTime == null) return '—';
  final d = dateTime.toLocal();
  return '${d.year}-${_two(d.month)}-${_two(d.day)} ${_two(d.hour)}:${_two(d.minute)}';
}

String formatRelative(DateTime? dateTime, {DateTime? now}) {
  if (dateTime == null) return '从未';
  final current = now ?? DateTime.now();
  final diff = current.difference(dateTime);
  if (diff.isNegative) return formatDateTime(dateTime);
  if (diff.inSeconds < 60) return '刚刚';
  if (diff.inMinutes < 60) return '${diff.inMinutes} 分钟前';
  if (diff.inHours < 24) return '${diff.inHours} 小时前';
  if (diff.inDays < 2) return '昨天';
  if (diff.inDays < 7) return '${diff.inDays} 天前';
  return formatDateTime(dateTime);
}

String? formatVersionLabel(String? version) {
  final v = version?.trim();
  if (v == null || v.isEmpty) return null;
  final cleaned = v.length > 32 ? v.substring(0, 32) : v;
  if (cleaned.toLowerCase().startsWith('v')) return cleaned;
  return 'v$cleaned';
}

String stripAppImageExtension(String fileName) {
  return fileName.replaceFirst(RegExp(r'\.appimage$', caseSensitive: false), '');
}

String friendlyNameFromFile(String fileName) {
  var base = stripAppImageExtension(fileName).trim();
  if (base.isEmpty) return fileName;
  base = base.replaceAll(RegExp(r'[._]+'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  if (base.isEmpty) return fileName;
  return base.length > 64 ? base.substring(0, 64).trim() : base;
}

/// 从文件名猜测版本号，例如 Foo-1.2.3-x86_64.AppImage -> 1.2.3。
String? extractVersionFromFileName(String fileName) {
  final base = stripAppImageExtension(fileName);
  final match = RegExp(r'(?:^|[-_ v])(\d+(?:\.\d+){1,3}(?:[-+~][0-9A-Za-z.-]+)?)').firstMatch(base);
  final raw = match?.group(1);
  if (raw == null) return null;
  const archSuffix = r'(?:x86_64|amd64|x64|aarch64|arm64|armhf|armv7l|i386|i686|x86|riscv64|ppc64le|s390x)$';
  return raw.replaceFirst(RegExp('[-_]$archSuffix', caseSensitive: false), '');
}

/// 清理单行文本，移除控制字符并限制长度。
String sanitizeSingleLine(String? raw, {int maxLength = 200}) {
  if (raw == null) return '';
  final cleaned = raw.replaceAll(RegExp(r'[\x00-\x1F\x7F]+'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  return cleaned.length > maxLength ? cleaned.substring(0, maxLength).trim() : cleaned;
}

String quoteForDisplay(String value, {int maxLength = 72}) {
  if (value.length <= maxLength) return value;
  final head = (maxLength * 0.55).floor();
  final tail = maxLength - head - 1;
  return '${value.substring(0, head)}…${value.substring(value.length - tail)}';
}

int compareNatural(String a, String b) {
  final lowerA = a.toLowerCase();
  final lowerB = b.toLowerCase();
  final chunksA = RegExp(r'\d+|\D+').allMatches(lowerA).map((m) => m.group(0)!).toList();
  final chunksB = RegExp(r'\d+|\D+').allMatches(lowerB).map((m) => m.group(0)!).toList();
  final len = chunksA.length < chunksB.length ? chunksA.length : chunksB.length;
  for (int i = 0; i < len; i++) {
    final ca = chunksA[i];
    final cb = chunksB[i];
    final na = int.tryParse(ca);
    final nb = int.tryParse(cb);
    int cmp;
    if (na != null && nb != null) {
      cmp = na.compareTo(nb);
    } else {
      cmp = ca.compareTo(cb);
    }
    if (cmp != 0) return cmp;
  }
  final byLength = chunksA.length.compareTo(chunksB.length);
  if (byLength != 0) return byLength;
  return a.compareTo(b);
}
