import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// One ustar entry; [type] '0' file, '5' dir, '2' symlink, '1' hard link.
Uint8List entry(
  String name, {
  String type = '0',
  List<int> data = const [],
  int mode = 420,
  String link = '',
}) {
  final header = Uint8List(512);
  void put(int offset, String value) =>
      header.setRange(offset, offset + value.length, utf8.encode(value));
  String octal(int value, int width) =>
      '${value.toRadixString(8).padLeft(width - 1, '0')}\u0000';
  put(0, name);
  put(100, octal(mode, 8));
  put(108, octal(0, 8));
  put(116, octal(0, 8));
  put(124, octal(data.length, 12));
  put(136, octal(0, 12));
  put(148, '        ');
  put(156, type);
  put(157, link);
  put(257, 'ustar\u000000');
  final sum = header.fold<int>(0, (a, b) => a + b);
  put(148, '${sum.toRadixString(8).padLeft(6, '0')}\u0000 ');
  final padded = Uint8List((data.length + 511) ~/ 512 * 512)..setAll(0, data);
  return Uint8List.fromList([...header, ...padded]);
}

List<int> tarGz(List<Uint8List> entries) =>
    gzip.encode([for (final e in entries) ...e, ...Uint8List(1024)]);

// Small independent ZIP32 writer: bitwise IEEE CRC, little-endian records.
List<int> zip(
  Map<String, String> files, {
  bool deflate = false,
  bool corrupt = false,
  int flags = 0,
  int mode = 0x81a4,
  int? declared,
}) {
  final out = BytesBuilder();
  final directory = BytesBuilder();
  List<int> word(int v) => [v & 255, (v >> 8) & 255];
  List<int> long(int v) => [...word(v), ...word(v >> 16)];
  for (final entry in files.entries) {
    final name = utf8.encode(entry.key);
    final data = utf8.encode(entry.value);
    final packed = deflate ? ZLibCodec(raw: true).encode(data) : data;
    var crc = 0xffffffff;
    for (final byte in data) {
      crc ^= byte;
      for (var i = 0; i < 8; i++) {
        crc = (crc >>> 1) ^ (crc.isOdd ? 0xedb88320 : 0);
      }
    }
    final fields = [
      ...word(20),
      ...word(flags),
      ...word(deflate ? 8 : 0),
      ...long(0),
      ...long(crc ^ (corrupt ? 0 : 0xffffffff)),
      ...long(packed.length),
      ...long(declared ?? data.length),
      ...word(name.length),
      ...word(0),
    ];
    directory.add([
      ...long(0x02014b50),
      ...word(0x0314),
      ...fields,
      ...long(0),
      ...word(0),
      ...long(mode << 16),
      ...long(out.length),
      ...name,
    ]);
    out.add([...long(0x04034b50), ...fields, ...name, ...packed]);
  }
  final start = out.length;
  return [
    ...out.takeBytes(),
    ...directory.toBytes(),
    ...long(0x06054b50),
    ...long(0),
    ...word(files.length),
    ...word(files.length),
    ...long(directory.length),
    ...long(start),
    ...word(0),
  ];
}
