import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:finepost_domain/finepost_domain.dart';

import 'archive_paths.dart';

const _unsafe = AppUpdateFailure(AppUpdateCode.archiveUnsafe);

extension on Uint8List {
  int u16(int at) => ByteData.sublistView(this).getUint16(at, Endian.little);
  int u32(int at) => ByteData.sublistView(this).getUint32(at, Endian.little);
}

final _crcTable = Uint32List.fromList(
  List.generate(256, (n) {
    var crc = n;
    for (var i = 0; i < 8; i++) {
      crc = (crc >>> 1) ^ (crc.isOdd ? 0xedb88320 : 0);
    }
    return crc;
  }),
);

Future<Uint8List> _read(RandomAccessFile file, int offset, int count) async {
  await file.setPosition(offset);
  final data = await file.read(count);
  if (data.length != count) throw _unsafe;
  return data;
}

final _device = RegExp(
  r'^(con|prn|aux|nul|conin\$|conout\$|com[0-9¹²³]|lpt[0-9¹²³]) *(\.|$)',
  caseSensitive: false,
);

String _safeName(String name) {
  if (name.endsWith('/')) name = name.substring(0, name.length - 1);
  if (name.length > 4096 || RegExp(r'[\x00-\x1f\\:*?"<>|]').hasMatch(name)) {
    throw _unsafe;
  }
  for (final part in name.split('/')) {
    if (part.isEmpty ||
        part.length > 255 ||
        part.endsWith('.') ||
        part.endsWith(' ') ||
        _device.hasMatch(part)) {
      throw _unsafe;
    }
  }
  return name;
}

Future<void> _checkExtra(RandomAccessFile file, int at, int length) async {
  if (length == 0) return;
  final extra = await _read(file, at, length);
  var i = 0;
  while (i < length) {
    // ZIP64 extended information changes the interpretation of sizes.
    if (i + 4 > length || extra.u16(i) == 1) throw _unsafe;
    i += 4 + extra.u16(i + 2);
    if (i > length) throw _unsafe;
  }
}

/// A single-disk ZIP32 with stored or raw-deflated files. Trust neither
/// the local sizes nor the directory: validate both and count inflated bytes.
Future<void> extractZip(
  String archive,
  String destination, {
  int maxBytes = 1024 * 1024 * 1024,
  int maxEntries = 20000,
}) async {
  if (await FileSystemEntity.type(destination, followLinks: false) !=
      FileSystemEntityType.notFound) {
    throw _unsafe;
  }
  final file = await File(archive).open();
  try {
    final length = await file.length();
    final offset = (length - 65535 - 22).clamp(0, length);
    final tail = await _read(file, offset, length - offset);
    var end = tail.length - 22;
    while (end >= 0 &&
        (tail.u32(end) != 0x06054b50 ||
            end + 22 + tail.u16(end + 20) != tail.length)) {
      end--;
    }
    if (end < 0 || tail.u32(end + 4) != 0) throw _unsafe;
    final count = tail.u16(end + 10);
    final start = tail.u32(end + 16);
    final limit = offset + end;
    if (count == 0 ||
        count == 0xffff ||
        start == 0xffffffff ||
        tail.u32(end + 12) == 0xffffffff ||
        count > maxEntries ||
        count != tail.u16(end + 8) ||
        start + tail.u32(end + 12) != limit) {
      throw _unsafe;
    }
    await Directory(destination).create(recursive: true);
    final paths = ArchivePaths(destination, maxEntries);
    final seen = <String>{};
    final spans = SplayTreeMap<int, int>();
    var cursor = start;
    var total = 0;
    for (var i = 0; i < count; i++) {
      final cd = await _read(file, cursor, 46);
      final flags = cd.u16(8);
      final method = cd.u16(10);
      final crc = cd.u32(16);
      final compressed = cd.u32(20);
      final size = cd.u32(24);
      final nameLength = cd.u16(28);
      final mode = cd.u32(38) >>> 16 & 0xf000;
      final local = cd.u32(42);
      total += size;
      if (cd.u32(0) != 0x02014b50 ||
          cd.u16(34) != 0 ||
          cd.u32(38) & 0x400 != 0 ||
          size == 0xffffffff ||
          compressed == 0xffffffff ||
          local == 0xffffffff ||
          flags & ~0x080e != 0 ||
          (method != 0 && method != 8) ||
          (method == 0 && compressed != size) ||
          total > maxBytes ||
          nameLength > 4096 ||
          local + 30 > start ||
          !const {0, 0x4000, 0x8000}.contains(mode)) {
        throw _unsafe;
      }
      final name = utf8.decode(await _read(file, cursor + 46, nameLength));
      await _checkExtra(file, cursor + 46 + nameLength, cd.u16(30));
      cursor += 46 + nameLength + cd.u16(30) + cd.u16(32);
      final path = _safeName(name);
      final directory = name.endsWith('/');
      if (cursor > limit ||
          !seen.add(path.toLowerCase()) ||
          (directory && (size != 0 || mode == 0x8000)) ||
          (!directory && mode == 0x4000)) {
        throw _unsafe;
      }

      final header = await _read(file, local, 30);
      final data = local + 30 + nameLength + header.u16(28);
      if (header.u32(0) != 0x04034b50 ||
          header.u16(6) != flags ||
          header.u32(18) == 0xffffffff ||
          header.u32(22) == 0xffffffff ||
          header.u16(8) != method ||
          data + compressed > start ||
          header.u16(26) != nameLength ||
          utf8.decode(await _read(file, local + 30, nameLength)) != name ||
          (flags & 8 == 0 &&
              (header.u32(14) != crc ||
                  header.u32(18) != compressed ||
                  header.u32(22) != size))) {
        throw _unsafe;
      }
      await _checkExtra(file, local + 30 + nameLength, header.u16(28));
      var endOfEntry = data + compressed;
      if (flags & 8 != 0) {
        final descriptor = await _read(file, endOfEntry, 16);
        final prefix = descriptor.u32(0) == 0x08074b50 ? 4 : 0;
        endOfEntry += prefix + 12;
        if (endOfEntry > start ||
            descriptor.u32(prefix) != crc ||
            descriptor.u32(prefix + 4) != compressed ||
            descriptor.u32(prefix + 8) != size) {
          throw _unsafe;
        }
      }
      final previous = spans.lastKeyBefore(local);
      final next = spans.firstKeyAfter(local);
      if (spans.containsKey(local) ||
          (previous != null && spans[previous]! > local) ||
          (next != null && endOfEntry > next)) {
        throw _unsafe;
      }
      spans[local] = endOfEntry;
      await paths.prepare(path, directory: directory);
      final target = File('$destination/$path');
      if (!directory) await target.create(exclusive: true);
      final output = directory ? null : await target.open(mode: FileMode.write);
      try {
        var actual = 0;
        var checksum = 0xffffffff;
        final input = File(archive).openRead(data, data + compressed);
        final bytes = method == 0
            ? input
            : input.transform(ZLibCodec(raw: true).decoder);
        await for (final chunk in bytes) {
          actual += chunk.length;
          if (actual > size) throw _unsafe;
          for (final byte in chunk) {
            checksum = _crcTable[(checksum ^ byte) & 255] ^ (checksum >>> 8);
          }
          await output?.writeFrom(chunk);
        }
        if (actual != size || (checksum ^ 0xffffffff) != crc) throw _unsafe;
        await output?.flush();
      } finally {
        await output?.close();
      }
    }
    if (cursor != limit) throw _unsafe;
  } on FormatException {
    throw _unsafe;
  } on FileSystemException {
    throw _unsafe;
  } finally {
    await file.close();
  }
}
