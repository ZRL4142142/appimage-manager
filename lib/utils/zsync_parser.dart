import 'formatters.dart';

/// zsync 控制文件头部的少量字段（只用于整文件下载校验，不实现分块差分）。
class ZsyncControl {
  const ZsyncControl({this.filename, this.url, required this.sha1, required this.length});
  final String? filename;
  final String? url;
  final String sha1;
  final int length;
}

/// 解析 zsyncmake 生成的文本头部。无法得到合法的 SHA-1 与 Length 时返回 null。
ZsyncControl? parseZsyncControl(String content) {
  final capped = content.length > 1024 * 1024 ? content.substring(0, 1024 * 1024) : content;
  final headers = <String, String>{};
  final lines = capped.split(RegExp(r'\r?\n'));
  for (int i = 0; i < lines.length && i < 64; i++) {
    final line = lines[i].trim();
    if (line.isEmpty) break;
    final idx = line.indexOf(':');
    if (idx <= 0) continue;
    final key = line.substring(0, idx).trim().toLowerCase();
    final value = line.substring(idx + 1).trim();
    if (key.isNotEmpty && value.isNotEmpty) headers[key] = value;
  }
  final rawSha1 = headers['sha-1'];
  if (rawSha1 == null || !RegExp(r'^[0-9a-fA-F]{40}$').hasMatch(rawSha1)) return null;
  final length = int.tryParse(headers['length'] ?? '');
  if (length == null || length <= 0) return null;
  final filenameRaw = headers['filename'];
  final filename = filenameRaw == null
      ? null
      : sanitizeSingleLine(filenameRaw.split('/').last, maxLength: 200);
  final urlRaw = headers['url'];
  final url = urlRaw == null ? null : sanitizeSingleLine(urlRaw, maxLength: 1024);
  return ZsyncControl(
    filename: filename == null || filename.isEmpty ? null : filename,
    url: url == null || url.isEmpty ? null : url,
    sha1: rawSha1.toLowerCase(),
    length: length,
  );
}
