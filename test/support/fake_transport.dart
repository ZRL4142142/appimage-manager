import 'dart:io';
import 'dart:typed_data';

import 'package:appimage_manager/services/update_transport.dart';

class FakeUpdateTransport implements UpdateTransport {
  FakeUpdateTransport({this.allowInsecureLoopback = false});

  final bool allowInsecureLoopback;
  final Map<String, Uint8List> bodies = <String, Uint8List>{};
  final List<String> requested = <String>[];

  @override
  bool isAllowedUri(Uri uri) {
    if (uri.userInfo.isNotEmpty) return false;
    final scheme = uri.scheme.toLowerCase();
    if (scheme == 'https') return uri.host.isNotEmpty;
    if (scheme == 'http' && allowInsecureLoopback) {
      return uri.host == '127.0.0.1' || uri.host == 'localhost';
    }
    return false;
  }

  @override
  Future<Uint8List> fetchBytes(
    Uri uri, {
    int maxBytes = 262144,
    Map<String, String> headers = const <String, String>{},
  }) async {
    requested.add(uri.toString());
    final body = bodies[uri.toString()];
    if (body == null) throw const UpdateTransportException('模拟更新源不存在该资源');
    if (body.length > maxBytes) throw const UpdateTransportException('更新源响应过大');
    return body;
  }

  @override
  Future<int> downloadToFile(
    Uri uri,
    File destination, {
    required int maxBytes,
    void Function(List<int> chunk)? onChunk,
    void Function(int received, int? total)? onProgress,
  }) async {
    requested.add(uri.toString());
    final body = bodies[uri.toString()];
    if (body == null) throw const UpdateTransportException('模拟更新源不存在该资源');
    if (body.length > maxBytes) throw const UpdateTransportException('下载内容超出允许的大小');
    final sink = destination.openWrite();
    int received = 0;
    try {
      const chunkSize = 1024;
      for (int offset = 0; offset < body.length; offset += chunkSize) {
        final end = (offset + chunkSize < body.length) ? offset + chunkSize : body.length;
        final chunk = body.sublist(offset, end);
        sink.add(chunk);
        received += chunk.length;
        onChunk?.call(chunk);
        onProgress?.call(received, body.length);
      }
      await sink.flush();
      await sink.close();
    } catch (_) {
      try {
        await sink.close();
      } catch (_) {}
      rethrow;
    }
    return received;
  }
}
