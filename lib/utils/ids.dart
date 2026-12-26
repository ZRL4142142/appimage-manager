import 'dart:convert';

import 'package:crypto/crypto.dart';

/// 由规范化绝对路径生成稳定的条目 ID。
String idForPath(String normalizedPath) {
  return sha1.convert(utf8.encode(normalizedPath)).toString().substring(0, 16);
}
