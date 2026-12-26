import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../utils/desktop_entry_codec.dart';
import '../utils/elf_reader.dart';
import '../utils/formatters.dart';
import 'app_environment.dart';

/// 单个 AppImage 的解析结果（与语言无关的原始字段 + 缓存图标路径）。
class AppImageMetadataCache {
  const AppImageMetadataCache({
    required this.mtimeMs,
    required this.sizeBytes,
    required this.arch,
    required this.appImageType,
    required this.names,
    required this.comments,
    required this.categories,
    required this.terminal,
    this.version,
    this.updateInfo,
    this.iconPath,
    this.metadataWarning,
  });

  static const int schema = 1;

  final int mtimeMs;
  final int sizeBytes;
  final String arch;
  final String appImageType;
  final Map<String, String> names;
  final Map<String, String> comments;
  final List<String> categories;
  final bool terminal;
  final String? version;
  final String? updateInfo;
  final String? iconPath;
  final String? metadataWarning;

  String? nameFor(String locale) => DesktopEntryData.pickLocalized(names, locale);
  String? commentFor(String locale) => DesktopEntryData.pickLocalized(comments, locale);

  factory AppImageMetadataCache.fromJson(Map<String, dynamic> json) {
    Map<String, String> readMap(Object? raw) {
      final out = <String, String>{};
      if (raw is Map) {
        raw.forEach((key, value) {
          if (value is String) out[key.toString()] = value;
        });
      }
      return out;
    }

    return AppImageMetadataCache(
      mtimeMs: (json['mtime_ms'] as num?)?.toInt() ?? 0,
      sizeBytes: (json['size_bytes'] as num?)?.toInt() ?? 0,
      arch: json['arch'] as String? ?? 'unknown',
      appImageType: json['appimage_type'] as String? ?? '未知格式',
      names: readMap(json['names']),
      comments: readMap(json['comments']),
      categories: (json['categories'] as List?)?.whereType<String>().toList(growable: false) ?? const <String>[],
      terminal: json['terminal'] as bool? ?? false,
      version: json['version'] as String?,
      updateInfo: json['update_info'] as String?,
      iconPath: json['icon_path'] as String?,
      metadataWarning: json['metadata_warning'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'schema': schema,
      'mtime_ms': mtimeMs,
      'size_bytes': sizeBytes,
      'arch': arch,
      'appimage_type': appImageType,
      'names': names,
      'comments': comments,
      'categories': categories,
      'terminal': terminal,
      if (version != null) 'version': version,
      if (updateInfo != null) 'update_info': updateInfo,
      if (iconPath != null) 'icon_path': iconPath,
      if (metadataWarning != null) 'metadata_warning': metadataWarning,
    };
  }
}

/// 只读解析 AppImage 元数据。
///
/// 安全约束：
/// - 绝不执行被扫描的 AppImage；仅读取 ELF 头部并调用受信任的 unsquashfs 以只读方式列举/读取。
/// - 所有外部命令均以参数数组启动，不经过 shell。
/// - 只读取白名单文件（.desktop、图标），限制输出字节数与执行时间。
class AppImageInspector {
  AppImageInspector(this.env);

  final AppEnvironment env;

  Future<AppImageMetadataCache> inspect({required String path, required String id}) async {
    final stat = await File(path).stat();
    final mtimeMs = stat.modified.millisecondsSinceEpoch;
    final sizeBytes = stat.size;

    final cached = await _readCache(id);
    if (cached != null && cached.mtimeMs == mtimeMs && cached.sizeBytes == sizeBytes) {
      final iconOk = cached.iconPath == null || File(cached.iconPath!).existsSync();
      final retryMissingTool = (cached.metadataWarning?.contains('缺少 unsquashfs') ?? false) && env.hasUnsquashfs();
      if (iconOk && !retryMissingTool) return cached;
    }

    final probe = probeElfFile(path);
    final result = await _buildMetadata(
      path: path,
      id: id,
      fileName: p.basename(path),
      mtimeMs: mtimeMs,
      sizeBytes: sizeBytes,
      probe: probe,
    );
    await _writeCache(id, result);
    return result;
  }

  Future<AppImageMetadataCache> _buildMetadata({
    required String path,
    required String id,
    required String fileName,
    required int mtimeMs,
    required int sizeBytes,
    required ElfProbe probe,
  }) async {
    final warnings = <String>[];
    Map<String, String> names = const <String, String>{};
    Map<String, String> comments = const <String, String>{};
    List<String> categories = const <String>[];
    bool terminal = false;
    String? version;
    String? iconPath;
    String? updateInfo = probe.updateInfo;

    if (probe.appImageType == 'AppImage 2') {
      final offset = _findSquashfsOffset(path, probe.elfEnd);
      if (offset == null) {
        warnings.add('未找到 SquashFS 数据区，文件可能不完整');
      } else {
        final tool = env.resolveUnsquashfs();
        final available = tool.contains('/') ? File(tool).existsSync() : env.resolveOnPath(tool) != null;
        if (!available) {
          warnings.add('缺少 unsquashfs，无法读取内置图标与描述');
        } else {
          try {
            final extracted = await _extractType2(
              path: path,
              offset: offset,
              id: id,
              tool: tool,
              fileName: fileName,
            );
            names = extracted.names;
            comments = extracted.comments;
            categories = extracted.categories;
            terminal = extracted.terminal;
            version = extracted.version;
            iconPath = extracted.iconPath;
            updateInfo ??= extracted.updateInfo;
            if (extracted.warning != null) warnings.add(extracted.warning!);
          } on _ToolFailure catch (e) {
            warnings.add(e.message);
          } catch (_) {
            warnings.add('解析内置元数据失败');
          }
        }
      }
    } else if (probe.appImageType == 'AppImage 1') {
      warnings.add('类型 1 AppImage 使用 ISO9660 格式，仅读取文件名与基础信息');
    } else if (!probe.isAppImage) {
      warnings.add('未检测到 AppImage 类型标记（AI 魔数），将按可执行文件管理');
    }

    version ??= extractVersionFromFileName(fileName);
    final cleanedUpdate = updateInfo == null ? null : sanitizeSingleLine(updateInfo, maxLength: 1024);
    return AppImageMetadataCache(
      mtimeMs: mtimeMs,
      sizeBytes: sizeBytes,
      arch: probe.arch,
      appImageType: probe.appImageType,
      names: Map<String, String>.unmodifiable(names),
      comments: Map<String, String>.unmodifiable(comments),
      categories: List<String>.unmodifiable(categories),
      terminal: terminal,
      version: version == null || version.isEmpty ? null : version,
      updateInfo: cleanedUpdate == null || cleanedUpdate.isEmpty ? null : cleanedUpdate,
      iconPath: iconPath,
      metadataWarning: warnings.isEmpty ? null : warnings.join('；'),
    );
  }

  // ---------------------------------------------------------------------------
  // SquashFS 定位与只读提取
  // ---------------------------------------------------------------------------

  int? _findSquashfsOffset(String path, int elfEnd) {
    RandomAccessFile? raf;
    try {
      raf = File(path).openSync(mode: FileMode.read);
      final length = raf.lengthSync();
      if (length < 4096 + 96) return null;

      bool validAt(int offset) {
        if (offset < 0 || offset + 64 > length) return false;
        final data = _readAt(raf!, offset, 64, length);
        if (data == null || data.length < 64) return false;
        return _isSquashfsSuperblock(data, 0, length - offset);
      }

      // 快路径：类型 2 AppImage 的 SquashFS 通常紧跟在 ELF 之后并按 4K 对齐。
      if (elfEnd > 0) {
        final hints = <int>{
          ((elfEnd + 4095) ~/ 4096) * 4096,
          ((elfEnd + 4095) ~/ 4096) * 4096 + 4096,
          ((elfEnd + 511) ~/ 512) * 512,
        };
        for (final hint in hints) {
          if (validAt(hint)) return hint;
        }
      }

      int? scan(int alignment) {
        const chunkSize = 1 << 20;
        const overlap = 128;
        int base = 0;
        while (base < length) {
          final readLen = math.min(chunkSize + overlap, length - base);
          if (readLen < 64) break;
          final data = _readAt(raf!, base, readLen, length);
          if (data == null) break;
          final first = ((base + alignment - 1) ~/ alignment) * alignment;
          final limit = base + data.length;
          for (int off = first; off + 64 <= limit; off += alignment) {
            final i = off - base;
            if (i < 0 || i + 64 > data.length) continue;
            if (data[i] == 0x68 && data[i + 1] == 0x73 && data[i + 2] == 0x71 && data[i + 3] == 0x73) {
              if (_isSquashfsSuperblock(data, i, length - off)) return off;
            }
          }
          if (base + chunkSize >= length) break;
          base += chunkSize;
        }
        return null;
      }

      return scan(4096) ?? scan(512);
    } catch (_) {
      return null;
    } finally {
      try {
        raf?.closeSync();
      } catch (_) {}
    }
  }

  Future<_Extracted> _extractType2({
    required String path,
    required int offset,
    required String id,
    required String tool,
    required String fileName,
  }) async {
    final listing = await _runTool(
      tool,
      <String>['-o', '$offset', '-ll', path],
      maxStdoutBytes: 8 * 1024 * 1024,
      timeout: const Duration(seconds: 15),
    );
    if (listing.exitCode != 0 || listing.outputTooLarge || listing.timedOut) {
      throw _ToolFailure(_describeToolFailure(listing, '无法读取 SquashFS 目录'));
    }
    final entries = _parseListing(listing.stdout);
    if (entries.isEmpty) {
      return const _Extracted(warning: '未在 AppImage 中找到有效文件');
    }

    DesktopEntryData? desktop;
    String? extractedUpdate;
    final desktopCandidates = _desktopCandidates(entries);
    for (final candidate in desktopCandidates.take(4)) {
      final result = await _runTool(
        tool,
        <String>['-cat', '-o', '$offset', path, candidate],
        maxStdoutBytes: 262144,
        timeout: const Duration(seconds: 10),
      );
      if (result.exitCode != 0 || result.outputTooLarge || result.timedOut) continue;
      final parsed = parseDesktopEntry(utf8.decode(result.stdout, allowMalformed: true));
      if (parsed != null) {
        desktop = parsed;
        extractedUpdate = parsed.updateInformation;
        break;
      }
    }

    String? iconPath;
    final iconCandidates = _iconCandidates(entries, desktop?.icon);
    int attempts = 0;
    for (final candidate in iconCandidates) {
      if (attempts >= 6) break;
      attempts++;
      final result = await _runTool(
        tool,
        <String>['-cat', '-o', '$offset', path, candidate],
        maxStdoutBytes: 4 * 1024 * 1024,
        timeout: const Duration(seconds: 10),
      );
      if (result.exitCode != 0 || result.outputTooLarge || result.timedOut) continue;
      final ext = _sniffIconExtension(result.stdout);
      if (ext == null) continue;
      try {
        iconPath = await _saveIcon(id, result.stdout, ext);
        break;
      } catch (_) {
        // 图标写入失败不应阻止元数据解析。
      }
    }

    String? warning;
    if (desktop == null) {
      warning = '未找到有效的 .desktop 元数据';
    }
    return _Extracted(
      names: desktop?.names ?? const <String, String>{},
      comments: desktop?.comments ?? const <String, String>{},
      categories: desktop?.categories ?? const <String>[],
      terminal: desktop?.terminal ?? false,
      version: desktop?.version,
      updateInfo: extractedUpdate,
      iconPath: iconPath,
      warning: warning,
    );
  }

  List<String> _desktopCandidates(Map<String, _SquashEntry> entries) {
    final candidates = <_SquashEntry>[];
    for (final entry in entries.values) {
      if (entry.isDir) continue;
      final path = entry.path;
      if (!path.endsWith('.desktop')) continue;
      if (!path.contains('/') || RegExp(r'^usr/share/applications/[^/]+\.desktop$').hasMatch(path)) {
        candidates.add(entry);
      }
    }
    int rank(String path) {
      if (!path.contains('/')) return 0;
      return 1;
    }

    candidates.sort((a, b) {
      final byRank = rank(a.path).compareTo(rank(b.path));
      if (byRank != 0) return byRank;
      return a.path.length.compareTo(b.path.length);
    });
    return candidates.map((e) => e.path).toList(growable: false);
  }

  List<String> _iconCandidates(Map<String, _SquashEntry> entries, String? iconRef) {
    final result = <String>[];
    final safeRef = _safeInnerPath(iconRef);
    String stem = '';
    String? refExt;
    if (safeRef != null) {
      final base = p.posix.basename(safeRef);
      final dot = base.lastIndexOf('.');
      if (dot > 0) {
        stem = base.substring(0, dot);
        refExt = base.substring(dot + 1).toLowerCase();
      } else {
        stem = base;
      }
      final entry = entries[safeRef];
      if (entry != null && !entry.isDir) result.add(safeRef);
    }

    const allowedExts = <String>['png', 'svg', 'jpg', 'jpeg'];
    final preferredExts = <String>[
      if (refExt != null && allowedExts.contains(refExt)) refExt,
      ...allowedExts.where((e) => e != refExt),
    ];

    if (stem.isNotEmpty && RegExp(r'^[A-Za-z0-9._+ -]+$').hasMatch(stem)) {
      for (final ext in preferredExts) {
        for (final prefix in const <String>['', 'usr/share/pixmaps/', 'usr/share/icons/']) {
          final candidate = '$prefix$stem.$ext';
          final entry = entries[candidate];
          if (entry != null && !entry.isDir && !result.contains(candidate)) result.add(candidate);
        }
      }

      final scored = <String, double>{};
      final stemLower = stem.toLowerCase();
      for (final entry in entries.values) {
        if (entry.isDir) continue;
        final path = entry.path;
        if (!(path.startsWith('usr/share/icons/') || path.startsWith('usr/share/pixmaps/'))) continue;
        final base = p.posix.basename(path).toLowerCase();
        if (!preferredExts.any((ext) => base == '$stemLower.$ext')) continue;
        double score = 0;
        if (path.startsWith('usr/share/icons/')) {
          score += 1000;
          if (path.startsWith('usr/share/icons/hicolor/')) score += 5000;
          if (path.contains('/apps/')) score += 1000;
          final sizeMatch = RegExp(r'/(\d{2,4})x\d{2,4}(?:@\d+x)?/').firstMatch(path);
          if (sizeMatch != null) score += double.parse(sizeMatch.group(1)!);
          if (path.contains('/scalable/')) score += 4096;
        } else {
          score += 500;
        }
        if (path.toLowerCase().endsWith('.png')) score += 50;
        scored[path] = score;
      }
      final sorted = scored.keys.toList()..sort((a, b) => scored[b]!.compareTo(scored[a]!));
      for (final path in sorted) {
        if (!result.contains(path)) result.add(path);
      }
    }

    const dirIcon = '.DirIcon';
    if (entries[dirIcon] != null && !entries[dirIcon]!.isDir && !result.contains(dirIcon)) {
      result.add(dirIcon);
    }
    final rootImages = entries.values
        .where((e) => !e.isDir && !e.path.contains('/') && RegExp(r'\.(png|svg|jpg|jpeg)$', caseSensitive: false).hasMatch(e.path))
        .map((e) => e.path)
        .toList()
      ..sort();
    for (final path in rootImages) {
      if (!result.contains(path)) result.add(path);
    }
    return result.take(12).toList(growable: false);
  }

  Map<String, _SquashEntry> _parseListing(Uint8List stdout) {
    final text = utf8.decode(stdout, allowMalformed: true);
    final map = <String, _SquashEntry>{};
    const marker = 'squashfs-root/';
    for (final rawLine in const LineSplitter().convert(text)) {
      final line = rawLine.trimRight();
      final idx = line.indexOf(marker);
      if (idx < 0) continue;
      final prefix = line.substring(0, idx).trim();
      if (prefix.isEmpty) continue;
      final typeChar = prefix[0];
      if (typeChar != '-' && typeChar != 'd' && typeChar != 'l') continue;
      var rest = line.substring(idx + marker.length);
      if (rest.isEmpty) continue;
      String? linkTarget;
      final arrow = rest.indexOf(' -> ');
      if (arrow >= 0) {
        linkTarget = rest.substring(arrow + 4).trim();
        rest = rest.substring(0, arrow);
      }
      final safe = _safeInnerPath(rest);
      if (safe == null) continue;
      map[safe] = _SquashEntry(
        safe,
        isDir: typeChar == 'd',
        isSymlink: typeChar == 'l',
        linkTarget: linkTarget,
      );
    }
    return map;
  }

  String? _sniffIconExtension(Uint8List bytes) {
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0D &&
        bytes[5] == 0x0A &&
        bytes[6] == 0x1A &&
        bytes[7] == 0x0A) {
      return 'png';
    }
    if (bytes.length >= 3 && bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) {
      return 'jpg';
    }
    if (bytes.isEmpty || bytes.length > 1024 * 1024) return null;
    final text = utf8.decode(bytes, allowMalformed: true);
    final lower = text.trimLeft().toLowerCase();
    if (!lower.startsWith('<svg') && !lower.startsWith('<?xml') && !lower.startsWith('<!--')) return null;
    if (lower.length > 1024 * 1024) return null;
    if (!lower.substring(0, math.min(lower.length, 4096)).contains('<svg')) return null;
    const banned = <String>[
      '<!entity',
      '<!doctype',
      '<script',
      '<foreignobject',
      'javascript:',
      '<image',
      'xlink:href="http',
      'href="http',
    ];
    if (banned.any(lower.contains)) return null;
    return 'svg';
  }

  Future<String> _saveIcon(String id, Uint8List bytes, String ext) async {
    await Directory(env.iconCacheDir).create(recursive: true);
    final targetPath = env.iconCachePath(id, ext);
    final tmp = File('$targetPath.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(targetPath);
    for (final other in const <String>['png', 'jpg', 'svg']) {
      if (other == ext) continue;
      try {
        final file = File(env.iconCachePath(id, other));
        if (await file.exists()) await file.delete();
      } catch (_) {}
    }
    return targetPath;
  }

  Future<_ToolResult> _runTool(
    String tool,
    List<String> args, {
    required int maxStdoutBytes,
    required Duration timeout,
  }) async {
    Process process;
    try {
      process = await Process.start(tool, args, runInShell: false);
    } on ProcessException catch (e) {
      return _ToolResult(-1, Uint8List(0), Uint8List(0), false, false, e.message);
    }
    try {
      await process.stdin.close();
    } catch (_) {}
    bool outputTooLarge = false;
    final outFuture = _collectBytes(process.stdout, maxStdoutBytes, truncate: false).catchError((Object _) {
      outputTooLarge = true;
      process.kill(ProcessSignal.sigkill);
      return Uint8List(0);
    });
    final errFuture = _collectBytes(process.stderr, 32 * 1024, truncate: true);
    bool timedOut = false;
    int exitCode;
    try {
      exitCode = await process.exitCode.timeout(timeout);
    } on TimeoutException {
      timedOut = true;
      process.kill(ProcessSignal.sigkill);
      exitCode = await process.exitCode.timeout(const Duration(seconds: 2), onTimeout: () => -9);
    }
    final out = await outFuture;
    final err = await errFuture;
    return _ToolResult(exitCode, out, err, timedOut, outputTooLarge);
  }

  Future<Uint8List> _collectBytes(Stream<List<int>> stream, int limit, {required bool truncate}) async {
    final builder = BytesBuilder(copy: false);
    int total = 0;
    await for (final chunk in stream) {
      if (truncate) {
        if (total < limit) {
          final remaining = limit - total;
          builder.add(chunk.length <= remaining ? chunk : chunk.sublist(0, remaining));
          total += math.min(chunk.length, remaining);
        }
      } else {
        total += chunk.length;
        if (total > limit) {
          throw const _OutputLimitExceeded();
        }
        builder.add(chunk);
      }
    }
    return builder.takeBytes();
  }

  String _describeToolFailure(_ToolResult result, String prefix) {
    if (result.timedOut) return '$prefix（超时）';
    if (result.outputTooLarge) return '$prefix（输出过大）';
    final err = utf8
        .decode(result.stderr, allowMalformed: true)
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (err.isEmpty) return '$prefix（退出码 ${result.exitCode}）';
    final short = err.length > 100 ? '${err.substring(0, 100)}…' : err;
    return '$prefix：$short';
  }

  // ---------------------------------------------------------------------------
  // 缓存
  // ---------------------------------------------------------------------------

  Future<AppImageMetadataCache?> _readCache(String id) async {
    try {
      final file = File(env.metaCachePath(id));
      if (!await file.exists()) return null;
      final stat = await file.stat();
      if (stat.size > 512 * 1024) return null;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map || decoded['schema'] != AppImageMetadataCache.schema) return null;
      return AppImageMetadataCache.fromJson(Map<String, dynamic>.from(decoded));
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeCache(String id, AppImageMetadataCache data) async {
    try {
      await Directory(env.metaCacheDir).create(recursive: true);
      final target = env.metaCachePath(id);
      final tmp = File('$target.tmp');
      await tmp.writeAsString(jsonEncode(data.toJson()), flush: true);
      await tmp.rename(target);
    } catch (_) {
      // 缓存写入失败不影响主流程。
    }
  }
}

String? _safeInnerPath(String? raw) {
  if (raw == null) return null;
  var s = raw.trim();
  if (s.isEmpty || s.contains('\x00')) return null;
  while (s.startsWith('./')) {
    s = s.substring(2);
  }
  while (s.startsWith('/')) {
    s = s.substring(1);
  }
  if (s.isEmpty) return null;
  final parts = s.split('/');
  for (final part in parts) {
    if (part.isEmpty || part == '.' || part == '..') return null;
  }
  return parts.join('/');
}

bool _isSquashfsSuperblock(Uint8List data, int offset, int remaining) {
  if (offset + 64 > data.length) return false;
  final bd = ByteData.sublistView(data, offset, offset + 64);
  final blockSize = bd.getUint32(12, Endian.little);
  final compression = bd.getUint16(20, Endian.little);
  final major = bd.getUint16(28, Endian.little);
  final bytesUsed = bd.getUint64(40, Endian.little);
  if (major != 4) return false;
  if (blockSize < 4096 || blockSize > (1 << 20) || (blockSize & (blockSize - 1)) != 0) return false;
  if (compression < 1 || compression > 8) return false;
  if (bytesUsed <= 0 || bytesUsed > remaining + 4096) return false;
  return true;
}

Uint8List? _readAt(RandomAccessFile raf, int offset, int length, int fileLength) {
  if (offset < 0 || length <= 0 || offset >= fileLength) return null;
  final len = math.min(length, fileLength - offset);
  raf.setPositionSync(offset);
  final data = raf.readSync(len);
  return data.isEmpty ? null : data;
}

class _SquashEntry {
  const _SquashEntry(this.path, {required this.isDir, required this.isSymlink, this.linkTarget});
  final String path;
  final bool isDir;
  final bool isSymlink;
  final String? linkTarget;
}

class _Extracted {
  const _Extracted({
    this.names = const <String, String>{},
    this.comments = const <String, String>{},
    this.categories = const <String>[],
    this.terminal = false,
    this.version,
    this.updateInfo,
    this.iconPath,
    this.warning,
  });

  final Map<String, String> names;
  final Map<String, String> comments;
  final List<String> categories;
  final bool terminal;
  final String? version;
  final String? updateInfo;
  final String? iconPath;
  final String? warning;
}

class _ToolResult {
  const _ToolResult(
    this.exitCode,
    this.stdout,
    this.stderr,
    this.timedOut,
    this.outputTooLarge,
    [this.launchError]
  );
  final int exitCode;
  final Uint8List stdout;
  final Uint8List stderr;
  final bool timedOut;
  final bool outputTooLarge;
  final String? launchError;
}

class _ToolFailure implements Exception {
  const _ToolFailure(this.message);
  final String message;
}

class _OutputLimitExceeded implements Exception {
  const _OutputLimitExceeded();
}
