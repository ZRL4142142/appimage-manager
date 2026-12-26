import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

/// 生成一个最小的类型 2 AppImage：64 字节 ELF/AppImage 头 + 4K 对齐 + SquashFS。
Future<void> writeSyntheticAppImage({
  required String destination,
  required String desktop,
  required Map<String, List<int>> files,
}) async {
  final work = await Directory.systemTemp.createTemp('appimage-fixture-');
  try {
    final root = Directory(p.join(work.path, 'root'));
    await root.create(recursive: true);
    await File(p.join(root.path, 'app.desktop')).writeAsString(desktop);
    for (final entry in files.entries) {
      final target = File(p.join(root.path, entry.key));
      await target.parent.create(recursive: true);
      await target.writeAsBytes(entry.value, flush: true);
    }
    final sqfs = p.join(work.path, 'fs.sqfs');
    final result = await Process.run('mksquashfs', <String>[
      root.path,
      sqfs,
      '-noappend',
      '-quiet',
      '-comp',
      'gzip',
    ]);
    if (result.exitCode != 0) {
      throw StateError('mksquashfs failed: ${result.stderr}');
    }
    final header = Uint8List(64);
    header[0] = 0x7F;
    header[1] = 0x45;
    header[2] = 0x4C;
    header[3] = 0x46;
    header[4] = 2; // 64-bit
    header[5] = 1; // little endian
    header[6] = 1;
    header[8] = 0x41; // A
    header[9] = 0x49; // I
    header[10] = 2;
    final bd = ByteData.sublistView(header);
    bd.setUint16(16, 2, Endian.little); // ET_EXEC
    bd.setUint16(18, 0xB7, Endian.little); // aarch64
    bd.setUint32(20, 1, Endian.little);
    bd.setUint16(52, 64, Endian.little);
    bd.setUint16(54, 56, Endian.little);
    bd.setUint16(58, 64, Endian.little);

    final sink = await File(destination).open(mode: FileMode.write);
    try {
      await sink.writeFrom(header);
      await sink.writeFrom(Uint8List(4096 - header.length));
      await sink.writeFrom(await File(sqfs).readAsBytes());
      await sink.flush();
    } finally {
      await sink.close();
    }
  } finally {
    try {
      await work.delete(recursive: true);
    } catch (_) {}
  }
}

const List<int> kPngBytes = <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0xF8, 0xCF, 0xC0, 0xF0,
  0x1F, 0x00, 0x05, 0x00, 0x01, 0xFF, 0x89, 0x99,
  0x3D, 0x1D, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45,
  0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
];

Uint8List utf8Bytes(String text) => Uint8List.fromList(utf8.encode(text));
