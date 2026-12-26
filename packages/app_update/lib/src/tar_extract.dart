import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:finepost_domain/finepost_domain.dart';

import 'archive_paths.dart';

const _block = 512;
const _unsafe = AppUpdateFailure(AppUpdateCode.archiveUnsafe);

/// Extract to a fresh directory, returning paths with executable bits.
/// Only macOS bundles may opt in to delayed, checked relative links.
Future<List<String>> extractTarGz(
  String archive,
  String destination, {
  bool allowIntraRootRelativeSymlinks = false,
  int maxBytes = 1024 * 1024 * 1024,
  int maxEntries = 20000,
}) async {
  final root = Directory(destination);
  if (await FileSystemEntity.type(destination, followLinks: false) !=
      FileSystemEntityType.notFound) {
    throw _unsafe;
  }
  await root.create(recursive: true);
  final paths = ArchivePaths(destination, maxEntries);
  final reader = _Reader(File(archive).openRead().transform(gzip.decoder));
  final seen = <String>{};
  final executables = <String>[];
  var total = 0;
  var entries = 0;
  String? longName;
  String? paxPath;
  String? paxLink;
  final links = <String, String>{};
  var metadata = 0;
  try {
    while (true) {
      final header = await reader.read(_block);
      if (header == null) throw _unsafe;
      if (header.every((b) => b == 0)) {
        final end = await reader.read(_block);
        if (end == null || end.any((b) => b != 0)) throw _unsafe;
        break;
      }
      if (++entries > maxEntries) throw _unsafe;
      _checksum(header);
      final type = header[156];
      final size = _octal(header, 124, 12);
      final padded = (size + _block - 1) ~/ _block * _block;
      switch (type) {
        case 0x4b: // GNU long link
        case 0x4c: // 'L' GNU long name
        case 0x78: // 'x' pax extended header
          metadata += size;
          if (size > 65536 || metadata > 16 * 1024 * 1024) throw _unsafe;
          final data = await reader.read(padded);
          if (data == null) throw _unsafe;
          final text = data.sublist(0, size);
          if (type == 0x4c) {
            longName = _cString(text);
          } else if (type == 0x4b) {
            paxLink = _cString(text);
          } else {
            final fields = _pax(text);
            paxPath = fields['path'] ?? paxPath;
            paxLink = fields['linkpath'] ?? paxLink;
          }
          continue;
      }
      final name =
          paxPath ??
          longName ??
          _joinUstar(
            _cString(header.sublist(345, 500)),
            _cString(header.sublist(0, 100)),
          );
      longName = null;
      paxPath = null;
      final relative = _safePath(name);
      final isDirectory = type == 0x35;
      final isFile = type == 0x30 || type == 0;
      final isLink = type == 0x32 && allowIntraRootRelativeSymlinks;
      if ((!isDirectory && !isFile && !isLink) ||
          (!isLink && paxLink != null) ||
          (!isFile && size != 0)) {
        throw _unsafe;
      }
      if (relative == null) {
        if (isDirectory) continue; // "./"
        throw _unsafe;
      }
      if (!seen.add(relative)) throw _unsafe;
      await paths.prepare(relative, directory: isDirectory);
      final path = '$destination/$relative';
      if (isLink) {
        links[relative] = paxLink ?? _cString(header.sublist(157, 257));
        paxLink = null;
        continue;
      }
      if (isDirectory) continue;
      total += size;
      if (total > maxBytes) throw _unsafe;
      if (await FileSystemEntity.type(path, followLinks: false) !=
          FileSystemEntityType.notFound) {
        throw _unsafe;
      }
      await File(path).create(exclusive: true);
      final file = await File(path).open(mode: FileMode.writeOnly);
      try {
        var left = size;
        while (left > 0) {
          final chunk = await reader.read(left < 65536 ? left : 65536);
          if (chunk == null) throw _unsafe;
          await file.writeFrom(chunk);
          left -= chunk.length;
        }
        await file.flush();
      } finally {
        await file.close();
      }
      if (!await reader.skip(padded - size)) throw _unsafe;
      if (_octal(header, 100, 8) & 0x49 != 0) executables.add(relative);
    }
    await _createLinks(destination, links);
  } on FileSystemException {
    throw _unsafe;
  } on FormatException {
    throw _unsafe;
  } finally {
    await reader.cancel();
  }
  return executables;
}

void _checksum(Uint8List header) {
  var sum = 0;
  for (var i = 0; i < _block; i++) {
    sum += i >= 148 && i < 156 ? 0x20 : header[i];
  }
  if (sum != _octal(header, 148, 8)) throw _unsafe;
}

int _octal(Uint8List bytes, int offset, int length) {
  if (bytes[offset] & 0x80 != 0) throw _unsafe; // base-256: too large
  final text = ascii
      .decode(bytes.sublist(offset, offset + length), allowInvalid: false)
      .replaceAll('\u0000', ' ')
      .trim();
  if (text.isEmpty) return 0;
  if (!RegExp(r'^[0-7]{1,12}$').hasMatch(text)) throw _unsafe;
  return int.parse(text, radix: 8);
}

String _cString(List<int> bytes) {
  final end = bytes.indexOf(0);
  if (end >= 0 && bytes.skip(end).any((b) => b != 0)) throw _unsafe;
  return utf8.decode(end < 0 ? bytes : bytes.sublist(0, end));
}

String _joinUstar(String prefix, String name) =>
    prefix.isEmpty ? name : '$prefix/$name';

Map<String, String> _pax(List<int> data) {
  var offset = 0;
  final fields = <String, String>{};
  while (offset < data.length) {
    final space = data.indexOf(0x20, offset);
    if (space <= offset) throw const FormatException('pax_length');
    final lengthText = ascii.decode(
      data.sublist(offset, space),
      allowInvalid: false,
    );
    if (!RegExp(r'^[0-9]+$').hasMatch(lengthText)) {
      throw const FormatException('pax_length');
    }
    final length = int.tryParse(lengthText);
    if (length == null ||
        length <= space - offset + 1 ||
        length > data.length - offset) {
      throw const FormatException('pax_length');
    }
    final end = offset + length;
    if (data[end - 1] != 0x0a) {
      throw const FormatException('pax_newline');
    }
    final recordStart = space + 1;
    final recordEnd = end - 1;
    final equals = data.indexOf(0x3d, recordStart);
    if (equals <= recordStart || equals >= recordEnd) {
      throw const FormatException('pax_record');
    }
    final key = utf8.decode(data.sublist(recordStart, equals));
    if (key == 'size' || key.startsWith('GNU.sparse.')) throw _unsafe;
    if (key == 'path' || key == 'linkpath') {
      fields[key] = utf8.decode(data.sublist(equals + 1, recordEnd));
    }
    offset = end;
  }
  return fields;
}

/// A relative path inside the destination, null for the archive root.
String? _safePath(String name) {
  if (name.isEmpty ||
      name.length > 4096 ||
      name.startsWith('/') ||
      name.contains(':') ||
      name.contains('\\') ||
      name.contains('\u0000')) {
    throw _unsafe;
  }
  final parts = name.split('/').where((p) => p.isNotEmpty && p != '.').toList();
  if (parts.isEmpty) return null;
  if (parts.any((p) => p == '..' || p.length > 255)) throw _unsafe;
  return parts.join('/');
}

/// Exact-length reads over a byte stream.
final class _Reader {
  _Reader(Stream<List<int>> stream) : _input = StreamIterator(stream);
  final StreamIterator<List<int>> _input;
  Uint8List _buffer = Uint8List(0);
  int _offset = 0;

  Future<bool> _fill() async {
    if (_offset < _buffer.length) return true;
    if (!await _input.moveNext()) return false;
    final chunk = _input.current;
    _buffer = chunk is Uint8List ? chunk : Uint8List.fromList(chunk);
    _offset = 0;
    return true;
  }

  /// Exactly [count] bytes, or null at the end of the stream.
  Future<Uint8List?> read(int count) async {
    final result = BytesBuilder(copy: false);
    while (result.length < count) {
      if (!await _fill()) return null;
      final take = (count - result.length).clamp(0, _buffer.length - _offset);
      result.add(Uint8List.sublistView(_buffer, _offset, _offset + take));
      _offset += take;
    }
    return result.takeBytes();
  }

  Future<bool> skip(int count) async {
    var left = count;
    while (left > 0) {
      if (!await _fill()) return false;
      final take = left.clamp(0, _buffer.length - _offset);
      _offset += take;
      left -= take;
    }
    return true;
  }

  Future<void> cancel() => _input.cancel();
}

// No archive data is written through a link. A link used as a parent
// collides with an already-created directory, regardless of archive order.
Future<void> _createLinks(String root, Map<String, String> links) async {
  final created = <Link>[];
  final bundles = <String, String>{};
  try {
    for (final entry in links.entries) {
      final name = entry.key;
      final parts = name.split('/');
      final app = parts.indexWhere((p) => p.endsWith('.app'));
      final target = entry.value;
      if (app < 0 ||
          app == parts.length - 1 ||
          target.isEmpty ||
          target.length > 4096 ||
          target.startsWith('/') ||
          target.contains('\\') ||
          target.contains(':') ||
          target.contains('\u0000')) {
        throw _unsafe;
      }
      var depth = parts.length - app - 2;
      var descended = false;
      for (final part in target.split('/')) {
        if (part.isEmpty || part == '.') continue;
        // A preceding component could itself be a link. In that case
        // lexical '..' and the filesystem's '..' have different parents.
        if (part == '..' && descended) throw _unsafe;
        if (part != '..') descended = true;
        depth += part == '..' ? -1 : 1;
        if (depth < 0) throw _unsafe;
      }
      if (depth == 0) throw _unsafe;
      final bundle = parts.take(app + 1).join('/');
      bundles[name] = await Directory('$root/$bundle').resolveSymbolicLinks();
    }
    for (final name in links.keys) {
      final link = Link('$root/$name');
      if (await FileSystemEntity.type(link.path, followLinks: false) !=
          FileSystemEntityType.notFound) {
        throw _unsafe;
      }
      await link.create(links[name]!);
      created.add(link);
    }
    // Resolve the complete chain, including case aliases on macOS.
    // Dangling links, cycles and escapes through another link are unsafe.
    for (final name in links.keys) {
      final bundle = bundles[name]!;
      final resolved = await Link('$root/$name').resolveSymbolicLinks();
      if (!resolved.startsWith('$bundle/')) throw _unsafe;
    }
  } catch (_) {
    for (final link in created.reversed) {
      await link.delete();
    }
    throw _unsafe;
  }
}
