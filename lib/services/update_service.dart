import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../models/appimage_entry.dart';
import '../models/update_models.dart';
import '../utils/formatters.dart';
import '../utils/version_utils.dart';
import '../utils/zsync_parser.dart';
import 'app_environment.dart';
import 'errors.dart';
import 'update_transport.dart';

enum UpdateSourceKind { manifest, zsync, githubReleases }

class UpdateSourceSpec {
  const UpdateSourceSpec({
    required this.kind,
    required this.label,
    this.manifestUrl,
    this.zsyncUrl,
    this.owner,
    this.repo,
    this.tag,
    this.pattern,
  });

  final UpdateSourceKind kind;
  final String label;
  final String? manifestUrl;
  final String? zsyncUrl;
  final String? owner;
  final String? repo;
  final String? tag;
  final String? pattern;
}

/// 解析更新来源：自定义 JSON 清单优先，其次使用 AppImage 内置更新信息。
UpdateSourceSpec? resolveUpdateSource(AppImageEntry entry) {
  final custom = entry.updateFeedUrl?.trim() ?? '';
  if (custom.isNotEmpty) {
    return UpdateSourceSpec(kind: UpdateSourceKind.manifest, label: 'JSON 清单', manifestUrl: custom);
  }
  final info = entry.updateInfo?.trim() ?? '';
  if (info.startsWith('zsync|')) {
    final url = info.substring('zsync|'.length).trim();
    if (url.isNotEmpty) return UpdateSourceSpec(kind: UpdateSourceKind.zsync, label: 'Zsync', zsyncUrl: url);
    return null;
  }
  if (info.startsWith('gh-releases-zsync|')) {
    final parts = info.split('|');
    if (parts.length >= 5) {
      final owner = parts[1].trim();
      final repo = parts[2].trim();
      final tag = parts[3].trim();
      final pattern = parts.sublist(4).join('|').trim();
      final validPart = RegExp(r'^[A-Za-z0-9_.-]+$');
      if (validPart.hasMatch(owner) && validPart.hasMatch(repo) && pattern.isNotEmpty && pattern.length <= 160) {
        return UpdateSourceSpec(
          kind: UpdateSourceKind.githubReleases,
          label: 'GitHub Releases',
          owner: owner,
          repo: repo,
          tag: tag.isEmpty ? 'latest' : tag,
          pattern: pattern,
        );
      }
    }
  }
  return null;
}

/// 管理器自行实现的更新流程：
/// 读取更新源（JSON 清单 / 内置 zsync / GitHub Releases）→ 计算本地摘要 →
/// 下载到同目录临时文件 → 校验大小与摘要 → 原子替换原文件。
class UpdateService {
  UpdateService(this.env, {UpdateTransport? transport, DateTime Function()? now})
      : transport = transport ?? HttpUpdateTransport(allowInsecureLoopback: env.allowInsecureUpdates),
        _now = now ?? DateTime.now;

  final AppEnvironment env;
  final UpdateTransport transport;
  final DateTime Function() _now;

  static const int _maxArtifactBytes = 8 * 1024 * 1024 * 1024;

  Future<UpdateSnapshot> checkForUpdate(AppImageEntry entry, {UpdateSourceSpec? source}) async {
    final nowMs = _now().millisecondsSinceEpoch;
    final spec = source ?? resolveUpdateSource(entry);
    if (spec == null) {
      final hasUnknownInternal = (entry.updateInfo?.trim().isNotEmpty ?? false);
      return UpdateSnapshot.error(
        checkedAtMs: nowMs,
        error: hasUnknownInternal ? '无法识别内置更新信息格式，请配置 JSON 更新清单' : '未配置更新源',
      );
    }
    if (!await File(entry.path).exists()) {
      return UpdateSnapshot.error(checkedAtMs: nowMs, error: 'AppImage 文件不存在');
    }
    try {
      switch (spec.kind) {
        case UpdateSourceKind.manifest:
          return await _checkManifest(entry, spec, nowMs);
        case UpdateSourceKind.zsync:
          return await _checkZsync(entry, spec, nowMs);
        case UpdateSourceKind.githubReleases:
          return await _checkGithub(entry, spec, nowMs);
      }
    } on UpdateTransportException catch (e) {
      return UpdateSnapshot.error(checkedAtMs: nowMs, error: e.message);
    } on UpdateFormatException catch (e) {
      return UpdateSnapshot.error(checkedAtMs: nowMs, error: e.message);
    } on FileSystemException catch (e) {
      return UpdateSnapshot.error(checkedAtMs: nowMs, error: '读取本地文件失败：${e.message}');
    } catch (e) {
      return UpdateSnapshot.error(checkedAtMs: nowMs, error: '检查更新失败：$e');
    }
  }

  Future<UpdateSnapshot> _checkManifest(
    AppImageEntry entry,
    UpdateSourceSpec spec,
    int nowMs,
  ) async {
    final uri = Uri.tryParse(spec.manifestUrl ?? '');
    if (uri == null) throw const UpdateFormatException('更新清单地址无效');
    if (!transport.isAllowedUri(uri)) throw const UpdateTransportException('更新清单地址必须使用 HTTPS');
    final bytes = await transport.fetchBytes(
      uri,
      maxBytes: 262144,
      headers: const <String, String>{'Accept': 'application/json'},
    );
    dynamic decoded;
    try {
      decoded = jsonDecode(utf8.decode(bytes));
    } catch (_) {
      throw const UpdateFormatException('更新清单不是有效的 JSON');
    }
    if (decoded is! Map) throw const UpdateFormatException('更新清单格式错误');
    final map = Map<String, dynamic>.from(decoded);

    final versionRaw = map['version'];
    if (versionRaw is! String && versionRaw is! num) {
      throw const UpdateFormatException('更新清单缺少 version 字段');
    }
    final version = sanitizeSingleLine(versionRaw.toString(), maxLength: 64);
    if (version.isEmpty) throw const UpdateFormatException('更新清单的 version 为空');
    final notes = map['notes'] == null ? null : sanitizeSingleLine(map['notes'].toString(), maxLength: 4000);
    final publishedAt =
        map['published_at'] == null ? null : sanitizeSingleLine(map['published_at'].toString(), maxLength: 40);

    final assetsRaw = map['assets'];
    if (assetsRaw is! Map) throw const UpdateFormatException('更新清单缺少 assets 字段');
    final asset = _pickAsset(assetsRaw, entry.arch);
    if (asset == null) throw UpdateFormatException('更新清单中缺少适用于 ${entry.arch} 的资源');
    final urlRaw = asset['url'];
    if (urlRaw is! String || urlRaw.trim().isEmpty) {
      throw const UpdateFormatException('更新资源的 url 无效');
    }
    final downloadUri = Uri.tryParse(urlRaw.trim());
    if (downloadUri == null || !transport.isAllowedUri(downloadUri)) {
      throw const UpdateTransportException('更新资源下载地址必须使用 HTTPS');
    }
    final sha256Hex = normalizeHexDigest(asset['sha256'], 64);
    if (sha256Hex == null) {
      throw const UpdateFormatException('更新资源缺少合法的 sha256 摘要，已拒绝使用该更新源');
    }
    int? size;
    final sizeRaw = asset['size'];
    if (sizeRaw != null) {
      if (sizeRaw is! num || sizeRaw <= 0 || sizeRaw > _maxArtifactBytes) {
        throw const UpdateFormatException('更新资源的 size 字段无效');
      }
      size = sizeRaw.toInt();
    }

    final comparison = compareVersions(version, entry.version);
    if (comparison < 0) {
      return UpdateSnapshot.upToDate(checkedAtMs: nowMs, latestVersion: version, sourceLabel: spec.label);
    }
    final localHash = await _digestFile(entry.path, 'sha256');
    if (comparison == 0 && localHash == sha256Hex) {
      return UpdateSnapshot.upToDate(checkedAtMs: nowMs, latestVersion: version, sourceLabel: spec.label);
    }
    return UpdateSnapshot.available(
      checkedAtMs: nowMs,
      latestVersion: version,
      downloadUrl: downloadUri.toString(),
      digest: sha256Hex,
      digestAlgorithm: 'sha256',
      sizeBytes: size,
      notes: notes,
      publishedAt: publishedAt,
      sourceLabel: spec.label,
    );
  }

  Map<String, dynamic>? _pickAsset(Map assetsRaw, String arch) {
    const aliases = <String, String>{
      'x86_64': 'x86_64',
      'amd64': 'x86_64',
      'x64': 'x86_64',
      'aarch64': 'aarch64',
      'arm64': 'aarch64',
      'armhf': 'armhf',
      'armv7l': 'armhf',
      'i386': 'i386',
      'i686': 'i386',
      'x86': 'i386',
      'riscv64': 'riscv64',
    };
    final wanted = aliases[arch.toLowerCase()] ?? arch.toLowerCase();
    for (final entry in assetsRaw.entries) {
      final key = entry.key.toString().trim().toLowerCase();
      final mapped = aliases[key] ?? key;
      if (mapped == wanted && entry.value is Map) {
        return Map<String, dynamic>.from(entry.value as Map);
      }
    }
    return null;
  }

  Future<UpdateSnapshot> _checkZsync(AppImageEntry entry, UpdateSourceSpec spec, int nowMs) async {
    final uri = Uri.tryParse(spec.zsyncUrl ?? '');
    if (uri == null || !transport.isAllowedUri(uri)) {
      throw const UpdateTransportException('Zsync 更新源地址必须使用 HTTPS');
    }
    final bytes = await transport.fetchBytes(uri, maxBytes: 1024 * 1024);
    final control = parseZsyncControl(utf8.decode(bytes, allowMalformed: true));
    if (control == null) throw const UpdateFormatException('更新源返回的 zsync 控制文件无效');
    Uri? target;
    if (control.url != null) {
      target = uri.resolve(control.url!);
    } else if (uri.path.toLowerCase().endsWith('.zsync')) {
      target = uri.replace(path: uri.path.substring(0, uri.path.length - 6));
    }
    if (target == null || !transport.isAllowedUri(target)) {
      throw const UpdateTransportException('zsync 控制文件指向的下载地址必须使用 HTTPS');
    }
    final targetName = control.filename ?? p.posix.basename(target.path);
    final versionGuess = extractVersionFromFileName(targetName);
    final local = await _digestFile(entry.path, 'sha1');
    if (local == control.sha1) {
      return UpdateSnapshot.upToDate(checkedAtMs: nowMs, latestVersion: versionGuess, sourceLabel: spec.label);
    }
    return UpdateSnapshot.available(
      checkedAtMs: nowMs,
      latestVersion: versionGuess,
      downloadUrl: target.toString(),
      digest: control.sha1,
      digestAlgorithm: 'sha1',
      sizeBytes: control.length,
      notes: 'Zsync 更新源检测到新的构建（下载整包并校验 SHA-1 与文件大小）',
      sourceLabel: spec.label,
    );
  }

  Future<UpdateSnapshot> _checkGithub(AppImageEntry entry, UpdateSourceSpec spec, int nowMs) async {
    final owner = spec.owner!;
    final repo = spec.repo!;
    final tag = spec.tag!.isEmpty ? 'latest' : spec.tag!;
    final apiPath = tag == 'latest'
        ? '/repos/$owner/$repo/releases/latest'
        : '/repos/$owner/$repo/releases/tags/${Uri.encodeComponent(tag)}';
    final apiUri = Uri.https('api.github.com', apiPath);
    final bytes = await transport.fetchBytes(
      apiUri,
      maxBytes: 1024 * 1024,
      headers: const <String, String>{
        'Accept': 'application/vnd.github+json',
        'X-GitHub-Api-Version': '2022-11-28',
      },
    );
    dynamic decoded;
    try {
      decoded = jsonDecode(utf8.decode(bytes));
    } catch (_) {
      throw const UpdateFormatException('GitHub Releases 返回了无效的 JSON');
    }
    if (decoded is! Map) throw const UpdateFormatException('GitHub Releases 返回格式错误');
    final release = Map<String, dynamic>.from(decoded);
    final rawAssets = release['assets'];
    if (rawAssets is! List) {
      final message = release['message'];
      throw UpdateFormatException('GitHub Release 中没有可下载资源${message is String ? '：$message' : ''}');
    }
    final assets = <String, String>{};
    for (final raw in rawAssets) {
      if (raw is Map && raw['name'] is String && raw['browser_download_url'] is String) {
        assets[raw['name'] as String] = raw['browser_download_url'] as String;
      }
    }
    final pattern = _wildcardToRegExp(spec.pattern!);
    String? zsyncName;
    for (final name in assets.keys) {
      if (pattern.hasMatch(name)) {
        zsyncName = name;
        break;
      }
    }
    if (zsyncName == null) {
      throw UpdateFormatException('Release 中没有匹配 ${spec.pattern} 的资源');
    }
    final zsyncUri = Uri.tryParse(assets[zsyncName] ?? '');
    if (zsyncUri == null || !transport.isAllowedUri(zsyncUri)) {
      throw const UpdateTransportException('Release 资源下载地址必须使用 HTTPS');
    }
    final zsyncBytes = await transport.fetchBytes(zsyncUri, maxBytes: 1024 * 1024);
    final control = parseZsyncControl(utf8.decode(zsyncBytes, allowMalformed: true));
    if (control == null) throw const UpdateFormatException('Release 中的 zsync 控制文件无效');

    Uri? target;
    String? targetName;
    final headerName = control.filename;
    if (headerName != null && assets.containsKey(headerName)) {
      target = Uri.tryParse(assets[headerName]!);
      targetName = headerName;
    }
    if (target == null) {
      final guess = zsyncName.toLowerCase().endsWith('.zsync')
          ? zsyncName.substring(0, zsyncName.length - 6)
          : null;
      if (guess != null && assets.containsKey(guess)) {
        target = Uri.tryParse(assets[guess]!);
        targetName = guess;
      }
    }
    if (target == null && control.url != null) {
      final resolved = zsyncUri.resolve(control.url!);
      final base = p.posix.basename(resolved.path);
      if (assets.containsKey(base)) {
        target = Uri.tryParse(assets[base]!);
        targetName = base;
      } else {
        target = resolved;
        targetName = base;
      }
    }
    if (target == null || targetName == null) {
      throw const UpdateFormatException('Release 中未找到与 zsync 控制文件对应的 AppImage 资源');
    }
    if (!transport.isAllowedUri(target)) {
      throw const UpdateTransportException('Release 资源下载地址必须使用 HTTPS');
    }

    final tagName = release['tag_name'] is String ? sanitizeSingleLine(release['tag_name'] as String, maxLength: 48) : '';
    final latestVersion = tagName.isNotEmpty ? tagName : extractVersionFromFileName(targetName);
    final notesRaw = release['body'] is String
        ? release['body'] as String
        : (release['name'] is String ? release['name'] as String : null);
    final notes = notesRaw == null ? null : sanitizeSingleLine(notesRaw, maxLength: 1500);
    final publishedAt = release['published_at'] is String
        ? sanitizeSingleLine(release['published_at'] as String, maxLength: 40)
        : null;

    final local = await _digestFile(entry.path, 'sha1');
    if (local == control.sha1) {
      return UpdateSnapshot.upToDate(checkedAtMs: nowMs, latestVersion: latestVersion, sourceLabel: spec.label);
    }
    return UpdateSnapshot.available(
      checkedAtMs: nowMs,
      latestVersion: latestVersion,
      downloadUrl: target.toString(),
      digest: control.sha1,
      digestAlgorithm: 'sha1',
      sizeBytes: control.length,
      notes: notes == null || notes.isEmpty ? '来自 GitHub Releases 的新版本' : notes,
      publishedAt: publishedAt,
      sourceLabel: spec.label,
    );
  }

  /// 下载、校验并原子替换。任何校验失败都不会改动原文件。
  Future<void> installUpdate(
    AppImageEntry entry,
    UpdateSnapshot snapshot, {
    void Function(String phase, double? progress)? onProgress,
  }) async {
    if (!snapshot.isAvailable) throw const AppManagerException('当前没有可安装的更新');
    final algorithm = (snapshot.digestAlgorithm ?? '').toLowerCase();
    if (algorithm != 'sha256' && algorithm != 'sha1') {
      throw const AppManagerException('更新摘要算法不受支持，已拒绝安装');
    }
    final normalizedDigest = normalizeHexDigest(snapshot.digest, algorithm == 'sha256' ? 64 : 40);
    if (normalizedDigest == null) throw const AppManagerException('更新摘要格式无效，已拒绝安装');
    final uri = Uri.tryParse(snapshot.downloadUrl ?? '');
    if (uri == null || !transport.isAllowedUri(uri)) {
      throw const AppManagerException('更新下载地址必须使用 HTTPS');
    }
    final expectedSize = snapshot.sizeBytes;
    if (expectedSize != null && (expectedSize <= 0 || expectedSize > _maxArtifactBytes)) {
      throw const AppManagerException('更新文件大小超出限制');
    }
    if (FileSystemEntity.typeSync(entry.path, followLinks: false) != FileSystemEntityType.file) {
      throw const AppManagerException('目标文件不存在或不是普通文件');
    }

    final target = File(entry.path);
    final dir = target.parent.path;
    final baseName = p.basename(entry.path);
    final stamp = _now().microsecondsSinceEpoch;
    final tempPath = p.join(dir, '.$baseName.update-$stamp.part');
    final backupPath = p.join(dir, '.$baseName.backup-$stamp');
    final tempFile = File(tempPath);

    final hash = algorithm == 'sha1' ? sha1 : sha256;
    final digestSink = _DigestSink();
    final hashInput = hash.startChunkedConversion(digestSink);
    int received = 0;
    try {
      onProgress?.call('downloading', 0.0);
      final maxBytes = expectedSize ?? _maxArtifactBytes;
      final bytes = await transport.downloadToFile(
        uri,
        tempFile,
        maxBytes: maxBytes,
        onChunk: (chunk) {
          hashInput.add(chunk);
          received += chunk.length;
        },
        onProgress: (got, total) {
          final denominator = expectedSize ?? total;
          final progress = (denominator != null && denominator > 0) ? (got / denominator).clamp(0.0, 1.0) : null;
          onProgress?.call('downloading', progress?.toDouble());
        },
      );
      hashInput.close();
      final actualDigest = digestSink.value?.toString().toLowerCase();
      if (bytes != received) received = bytes;
      if (expectedSize != null && bytes != expectedSize) {
        throw AppManagerException(
          '更新校验失败：文件大小与更新源不一致（预期 $expectedSize 字节，实际 $bytes 字节）',
        );
      }
      if (actualDigest == null || actualDigest != normalizedDigest) {
        throw AppManagerException(
          '更新校验失败：文件 ${algorithm.toUpperCase()} 与更新源不一致，已放弃替换',
        );
      }
      onProgress?.call('installing', 1.0);

      final chmod = env.resolveOnPath('chmod') ?? '/bin/chmod';
      ProcessResult chmodResult;
      try {
        chmodResult = await Process.run(chmod, <String>['755', tempPath]);
      } on ProcessException {
        throw const AppManagerException('无法设置更新文件的执行权限');
      }
      if (chmodResult.exitCode != 0) throw const AppManagerException('无法设置更新文件的执行权限');

      bool movedOld = false;
      try {
        if (await target.exists()) {
          await target.rename(backupPath);
          movedOld = true;
        }
        await tempFile.rename(entry.path);
      } catch (e) {
        if (movedOld && !await target.exists()) {
          try {
            await File(backupPath).rename(entry.path);
          } catch (_) {}
        }
        throw AppManagerException('替换 AppImage 失败：$e');
      }
      if (movedOld) {
        try {
          await File(backupPath).delete();
        } catch (_) {}
      }
      onProgress?.call('done', 1.0);
    } catch (e) {
      try {
        hashInput.close();
      } catch (_) {}
      try {
        if (await tempFile.exists()) await tempFile.delete();
      } catch (_) {}
      if (e is AppManagerException) rethrow;
      if (e is UpdateTransportException) throw AppManagerException('下载更新失败：${e.message}');
      throw AppManagerException('安装更新失败：$e');
    }
  }

  Future<String> _digestFile(String path, String algorithm) async {
    final hash = algorithm == 'sha1' ? sha1 : sha256;
    final sink = _DigestSink();
    final input = hash.startChunkedConversion(sink);
    await for (final chunk in File(path).openRead()) {
      input.add(chunk);
    }
    input.close();
    final value = sink.value;
    if (value == null) throw StateError('无法计算文件摘要');
    return value.toString();
  }
}

RegExp _wildcardToRegExp(String pattern) {
  final buffer = StringBuffer('^');
  for (final rune in pattern.runes) {
    final ch = String.fromCharCode(rune);
    if (ch == '*') {
      buffer.write('.*');
    } else if (ch == '?') {
      buffer.write('.');
    } else {
      buffer.write(RegExp.escape(ch));
    }
  }
  buffer.write('\$');
  return RegExp(buffer.toString(), caseSensitive: false);
}

class _DigestSink implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) {
    value = data;
  }

  @override
  void close() {}
}
