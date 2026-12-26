import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

class UpdateTransportException implements Exception {
  const UpdateTransportException(this.message);
  final String message;

  @override
  String toString() => message;
}

class UpdateFormatException implements Exception {
  const UpdateFormatException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// 更新下载通道抽象，便于测试时注入假实现。
abstract class UpdateTransport {
  bool isAllowedUri(Uri uri);

  Future<Uint8List> fetchBytes(
    Uri uri, {
    int maxBytes = 262144,
    Map<String, String> headers = const <String, String>{},
  });

  Future<int> downloadToFile(
    Uri uri,
    File destination, {
    required int maxBytes,
    void Function(List<int> chunk)? onChunk,
    void Function(int received, int? total)? onProgress,
  });
}

/// 基于 dart:io HttpClient 的严格传输实现。
///
/// 安全边界：仅允许 HTTPS（调试模式下允许回环地址 HTTP）、禁止 URL 内嵌凭据、
/// 手动处理重定向并逐跳校验协议、限制大小与无数据超时。
class HttpUpdateTransport implements UpdateTransport {
  HttpUpdateTransport({required this.allowInsecureLoopback, HttpClient Function()? clientFactory})
      : _clientFactory = clientFactory ?? HttpClient.new;

  final bool allowInsecureLoopback;
  final HttpClient Function() _clientFactory;

  @override
  bool isAllowedUri(Uri uri) {
    if (uri.userInfo.isNotEmpty) return false;
    final scheme = uri.scheme.toLowerCase();
    if (scheme == 'https') return uri.host.isNotEmpty;
    if (scheme == 'http' && allowInsecureLoopback) {
      final host = uri.host.toLowerCase();
      return host == '127.0.0.1' || host == 'localhost' || host == '::1';
    }
    return false;
  }

  Future<_OpenedResponse> _open(
    Uri uri, {
    Map<String, String> headers = const <String, String>{},
  }) async {
    Uri current = uri.removeFragment();
    for (int redirect = 0; redirect <= 5; redirect++) {
      if (!isAllowedUri(current)) {
        throw const UpdateTransportException('更新源必须使用 HTTPS，且不能包含凭据');
      }
      final client = _clientFactory()
        ..connectionTimeout = const Duration(seconds: 20)
        ..idleTimeout = const Duration(seconds: 30)
        ..userAgent = 'AppImageManager/1.0';
      try {
        final request = await client.getUrl(current).timeout(const Duration(seconds: 25));
        request.followRedirects = false;
        headers.forEach(request.headers.set);
        final response = await request.close().timeout(const Duration(seconds: 30));
        if (response.isRedirect) {
          final location = response.headers.value(HttpHeaders.locationHeader);
          await response.drain<void>().catchError((Object _) {});
          client.close(force: true);
          if (location == null || location.isEmpty) {
            throw const UpdateTransportException('更新源返回了无效的重定向');
          }
          current = current.resolve(location).removeFragment();
          continue;
        }
        if (response.statusCode != 200) {
          await response.drain<void>().catchError((Object _) {});
          client.close(force: true);
          throw UpdateTransportException(_httpErrorMessage(response.statusCode, current));
        }
        return _OpenedResponse(client, response, current);
      } on UpdateTransportException {
        client.close(force: true);
        rethrow;
      } on TimeoutException {
        client.close(force: true);
        throw const UpdateTransportException('连接更新源超时');
      } on SocketException catch (e) {
        client.close(force: true);
        throw UpdateTransportException('无法连接更新源：${e.message}');
      } on HandshakeException catch (e) {
        client.close(force: true);
        throw UpdateTransportException('TLS 握手失败：${e.message}');
      } on HttpException catch (e) {
        client.close(force: true);
        throw UpdateTransportException('更新源请求失败：${e.message}');
      } catch (_) {
        client.close(force: true);
        rethrow;
      }
    }
    throw const UpdateTransportException('更新源重定向次数过多');
  }

  @override
  Future<Uint8List> fetchBytes(
    Uri uri, {
    int maxBytes = 262144,
    Map<String, String> headers = const <String, String>{},
  }) async {
    final opened = await _open(uri, headers: headers);
    try {
      final contentLength = opened.response.contentLength;
      if (contentLength > maxBytes) {
        throw const UpdateTransportException('更新源响应过大');
      }
      final builder = BytesBuilder(copy: false);
      int total = 0;
      await for (final chunk in opened.response.timeout(const Duration(seconds: 45))) {
        total += chunk.length;
        if (total > maxBytes) {
          throw const UpdateTransportException('更新源响应过大');
        }
        builder.add(chunk);
      }
      return builder.takeBytes();
    } on TimeoutException {
      throw const UpdateTransportException('读取更新源超时');
    } on SocketException catch (e) {
      throw UpdateTransportException('读取更新源失败：${e.message}');
    } finally {
      opened.client.close(force: true);
    }
  }

  @override
  Future<int> downloadToFile(
    Uri uri,
    File destination, {
    required int maxBytes,
    void Function(List<int> chunk)? onChunk,
    void Function(int received, int? total)? onProgress,
  }) async {
    final opened = await _open(uri);
    IOSink? sink;
    try {
      final declared = opened.response.contentLength;
      if (declared > maxBytes) {
        throw const UpdateTransportException('下载内容超出允许的大小');
      }
      final total = declared > 0 ? declared : null;
      sink = destination.openWrite();
      int received = 0;
      await for (final chunk in opened.response.timeout(const Duration(seconds: 45))) {
        received += chunk.length;
        if (received > maxBytes) {
          throw const UpdateTransportException('下载内容超出允许的大小');
        }
        sink.add(chunk);
        onChunk?.call(chunk);
        onProgress?.call(received, total);
      }
      await sink.flush();
      await sink.close();
      sink = null;
      if (declared >= 0 && received != declared) {
        throw const UpdateTransportException('下载不完整：连接提前关闭');
      }
      return received;
    } on TimeoutException {
      throw const UpdateTransportException('下载更新超时');
    } on SocketException catch (e) {
      throw UpdateTransportException('下载更新失败：${e.message}');
    } on HttpException catch (e) {
      throw UpdateTransportException('下载更新失败：${e.message}');
    } finally {
      if (sink != null) {
        try {
          await sink.close();
        } catch (_) {}
      }
      opened.client.close(force: true);
    }
  }

  String _httpErrorMessage(int code, Uri uri) {
    if (code == 403 || code == 429) {
      if (uri.host.toLowerCase().contains('github')) {
        return '更新源拒绝访问（HTTP $code，可能触发了 GitHub API 速率限制）';
      }
      return '更新源拒绝访问（HTTP $code）';
    }
    if (code == 404) return '更新源或资源不存在（HTTP 404）';
    if (code >= 500) return '更新源暂时不可用（HTTP $code）';
    return '更新源返回错误（HTTP $code）';
  }
}

class _OpenedResponse {
  const _OpenedResponse(this.client, this.response, this.finalUri);
  final HttpClient client;
  final HttpClientResponse response;
  final Uri finalUri;
}

String decodeUtf8Strict(Uint8List bytes) => utf8.decode(bytes);
