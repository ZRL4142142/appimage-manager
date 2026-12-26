/// 版本号与摘要校验工具（纯 Dart）。
List<int> _numericParts(String? value) {
  if (value == null) return const <int>[];
  return RegExp(r'\d+')
      .allMatches(value)
      .map((m) => int.tryParse(m.group(0)!) ?? 0)
      .take(4)
      .toList(growable: false);
}

/// 比较版本号中的数字段：>0 表示 a 比 b 新，<0 表示更旧，0 表示相等或无法判断。
int compareVersions(String? a, String? b) {
  final pa = _numericParts(a);
  final pb = _numericParts(b);
  if (pa.isEmpty || pb.isEmpty) return 0;
  final len = pa.length > pb.length ? pa.length : pb.length;
  for (int i = 0; i < len; i++) {
    final va = i < pa.length ? pa[i] : 0;
    final vb = i < pb.length ? pb[i] : 0;
    if (va != vb) return va.compareTo(vb);
  }
  return 0;
}

/// 校验并规范化十六进制摘要；不合法时返回 null。
String? normalizeHexDigest(Object? raw, int expectedLength) {
  if (raw is! String) return null;
  final value = raw.trim().toLowerCase();
  if (value.length != expectedLength) return null;
  if (!RegExp(r'^[0-9a-f]+$').hasMatch(value)) return null;
  return value;
}

String digestAlgorithmForLength(int? length) {
  if (length == 64) return 'sha256';
  if (length == 40) return 'sha1';
  return 'sha256';
}
