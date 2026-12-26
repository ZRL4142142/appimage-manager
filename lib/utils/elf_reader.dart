import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

/// 仅通过读取 ELF 头部/节表得到的信息，不执行文件。
class ElfProbe {
  const ElfProbe({
    required this.isElf,
    required this.arch,
    required this.appImageType,
    this.updateInfo,
    this.elfEnd = 0,
  });

  final bool isElf;
  final String arch;

  /// 'AppImage 2' / 'AppImage 1' / 'ELF 可执行文件' / '未知格式'
  final String appImageType;
  final String? updateInfo;

  /// ELF 头、程序段与节表覆盖到的大致文件末尾（用于定位 SquashFS）。
  final int elfEnd;

  bool get isAppImage => appImageType == 'AppImage 1' || appImageType == 'AppImage 2';
}

ElfProbe probeElfFile(String path) {
  final file = File(path);
  RandomAccessFile? raf;
  try {
    raf = file.openSync(mode: FileMode.read);
    final length = raf.lengthSync();
    if (length < 16) return const ElfProbe(isElf: false, arch: 'unknown', appImageType: '未知格式');
    final header = _readAt(raf, 0, math.min(64, length), length)!;
    final isElf = header.length >= 4 && header[0] == 0x7F && header[1] == 0x45 && header[2] == 0x4C && header[3] == 0x46;
    String? typeLabel;
    if (header.length >= 11 && header[8] == 0x41 && header[9] == 0x49) {
      if (header[10] == 2) typeLabel = 'AppImage 2';
      if (header[10] == 1) typeLabel = 'AppImage 1';
    }
    if (!isElf) {
      return ElfProbe(isElf: false, arch: 'unknown', appImageType: typeLabel ?? '未知格式');
    }
    final elfClass = header.length > 4 ? header[4] : 0;
    final dataEncoding = header.length > 5 ? header[5] : 1;
    final endian = dataEncoding == 2 ? Endian.big : Endian.little;
    final is64 = elfClass == 2;
    final machine = header.length >= 20 ? _u16(header, 0x12, endian) : 0;
    final arch = _archName(machine, is64);
    final label = typeLabel ?? 'ELF 可执行文件';
    try {
      final info = _readElfMetadata(raf, header, length, endian, is64);
      return ElfProbe(isElf: true, arch: arch, appImageType: label, updateInfo: info.updateInfo, elfEnd: info.elfEnd);
    } catch (_) {
      return ElfProbe(isElf: true, arch: arch, appImageType: label);
    }
  } catch (_) {
    return const ElfProbe(isElf: false, arch: 'unknown', appImageType: '未知格式');
  } finally {
    try {
      raf?.closeSync();
    } catch (_) {}
  }
}

/// 只读取前 11 字节判断 AppImage 魔数（AI\x01/AI\x02），用于导入校验。
bool hasAppImageMagic(String path) {
  RandomAccessFile? raf;
  try {
    raf = File(path).openSync(mode: FileMode.read);
    final data = raf.readSync(11);
    return data.length >= 11 && data[8] == 0x41 && data[9] == 0x49 && (data[10] == 1 || data[10] == 2);
  } catch (_) {
    return false;
  } finally {
    try {
      raf?.closeSync();
    } catch (_) {}
  }
}

class _ElfMetadata {
  const _ElfMetadata({this.updateInfo, this.elfEnd = 0});
  final String? updateInfo;
  final int elfEnd;
}

_ElfMetadata _readElfMetadata(RandomAccessFile raf, Uint8List header, int fileLength, Endian endian, bool is64) {
  int end = 0;
  int phoff;
  int phentsize;
  int phnum;
  int shoff;
  int shentsize;
  int shnum;
  int shstrndx;
  if (is64) {
    if (header.length < 64) return const _ElfMetadata();
    phoff = _u64(header, 0x20, endian);
    shoff = _u64(header, 0x28, endian);
    phentsize = _u16(header, 0x36, endian);
    phnum = _u16(header, 0x38, endian);
    shentsize = _u16(header, 0x3A, endian);
    shnum = _u16(header, 0x3C, endian);
    shstrndx = _u16(header, 0x3E, endian);
  } else {
    if (header.length < 52) return const _ElfMetadata();
    phoff = _u32(header, 0x1C, endian);
    shoff = _u32(header, 0x20, endian);
    phentsize = _u16(header, 0x2A, endian);
    phnum = _u16(header, 0x2C, endian);
    shentsize = _u16(header, 0x2E, endian);
    shnum = _u16(header, 0x30, endian);
    shstrndx = _u16(header, 0x32, endian);
  }

  final phCount = math.min(phnum, 256);
  if (phoff > 0 && phentsize >= (is64 ? 56 : 32) && phCount > 0) {
    final table = _readAt(raf, phoff, phCount * phentsize, fileLength);
    if (table != null) {
      for (int i = 0; i < phCount; i++) {
        final base = i * phentsize;
        if (base + phentsize > table.length) break;
        final type = _u32(table, base, endian);
        if (type == 0) continue;
        final offset = is64 ? _u64(table, base + 8, endian) : _u32(table, base + 4, endian);
        final filesz = is64 ? _u64(table, base + 32, endian) : _u32(table, base + 16, endian);
        if (offset > 0 && filesz > 0 && offset + filesz <= fileLength) {
          end = math.max(end, offset + filesz);
        }
      }
    }
  }

  String? updateInfo;
  final shCount = math.min(shnum, 512);
  if (shoff > 0 && shentsize >= (is64 ? 64 : 40) && shCount > 0) {
    final table = _readAt(raf, shoff, shCount * shentsize, fileLength);
    if (table != null) {
      final sections = <_Section>[];
      for (int i = 0; i < shCount; i++) {
        final base = i * shentsize;
        if (base + shentsize > table.length) break;
        final nameOff = _u32(table, base, endian);
        final type = _u32(table, base + 4, endian);
        final offset = is64 ? _u64(table, base + 24, endian) : _u32(table, base + 16, endian);
        final size = is64 ? _u64(table, base + 32, endian) : _u32(table, base + 20, endian);
        sections.add(_Section(nameOff, type, offset, size));
        if (type != 8 && type != 0 && size > 0 && offset > 0 && offset + size <= fileLength) {
          end = math.max(end, offset + size);
        }
      }
      if (shstrndx < sections.length) {
        final strSec = sections[shstrndx];
        final strSize = math.min(strSec.size, 1024 * 1024);
        final strTable = _readAt(raf, strSec.offset, strSize, fileLength);
        if (strTable != null) {
          for (final section in sections) {
            final name = _readCString(strTable, section.nameOffset, 128);
            if (name == '.upd_info' && section.size > 0) {
              final raw = _readAt(raf, section.offset, math.min(section.size, 1024), fileLength);
              if (raw != null) {
                updateInfo = _cleanUpdateInfo(raw);
              }
              break;
            }
          }
        }
      }
    }
  }
  return _ElfMetadata(updateInfo: updateInfo, elfEnd: end);
}

class _Section {
  const _Section(this.nameOffset, this.type, this.offset, this.size);
  final int nameOffset;
  final int type;
  final int offset;
  final int size;
}

String? _cleanUpdateInfo(Uint8List raw) {
  int end = raw.indexOf(0);
  if (end < 0) end = raw.length;
  final slice = raw.sublist(0, end);
  String text;
  try {
    text = utf8.decode(slice, allowMalformed: true);
  } catch (_) {
    return null;
  }
  final out = StringBuffer();
  for (final rune in text.runes) {
    if (rune >= 0x20 && rune != 0x7F) out.writeCharCode(rune);
  }
  final cleaned = out.toString().trim();
  if (cleaned.isEmpty) return null;
  return cleaned.length > 1024 ? cleaned.substring(0, 1024) : cleaned;
}

String _readCString(Uint8List data, int offset, int maxLength) {
  if (offset < 0 || offset >= data.length) return '';
  final end = math.min(data.length, offset + maxLength);
  int i = offset;
  while (i < end && data[i] != 0) {
    i++;
  }
  return utf8.decode(data.sublist(offset, i), allowMalformed: true);
}

Uint8List? _readAt(RandomAccessFile raf, int offset, int length, int fileLength) {
  if (offset < 0 || length <= 0 || offset >= fileLength) return null;
  final len = math.min(length, fileLength - offset);
  raf.setPositionSync(offset);
  final data = raf.readSync(len);
  return data.isEmpty ? null : data;
}

int _u16(Uint8List data, int offset, Endian endian) {
  if (offset < 0 || offset + 2 > data.length) return 0;
  return ByteData.sublistView(data, offset, offset + 2).getUint16(0, endian);
}

int _u32(Uint8List data, int offset, Endian endian) {
  if (offset < 0 || offset + 4 > data.length) return 0;
  return ByteData.sublistView(data, offset, offset + 4).getUint32(0, endian);
}

int _u64(Uint8List data, int offset, Endian endian) {
  if (offset < 0 || offset + 8 > data.length) return 0;
  return ByteData.sublistView(data, offset, offset + 8).getUint64(0, endian);
}

String _archName(int machine, bool is64) {
  switch (machine) {
    case 0x03:
      return 'i386';
    case 0x08:
      return is64 ? 'mips64' : 'mips';
    case 0x14:
      return 'ppc';
    case 0x15:
      return 'ppc64';
    case 0x16:
      return 's390x';
    case 0x28:
      return 'armhf';
    case 0x3E:
      return 'x86_64';
    case 0xB7:
      return 'aarch64';
    case 0xF3:
      return is64 ? 'riscv64' : 'riscv32';
    default:
      return 'unknown';
  }
}
