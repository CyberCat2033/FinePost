import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:finepost_domain/finepost_domain.dart';

import 'ed25519.dart';
import 'update_directory.dart';

/// Only HTTPS to the repository's release paths on github.com, and redirects
/// from there to GitHub's release asset CDN. Credentials, other ports and
/// every other host are refused.
bool appUpdateUriAllowed(Uri uri, {required bool redirected}) {
  if (uri.scheme != 'https' ||
      uri.userInfo.isNotEmpty ||
      uri.hasFragment ||
      (uri.hasPort && uri.port != 443)) {
    return false;
  }
  if (uri.host == 'github.com') {
    return uri.path.startsWith(appUpdateRepositoryPath) &&
        !uri.path.contains('%') &&
        !uri.path.contains('\\');
  }
  return redirected && appUpdateRedirectHosts.contains(uri.host);
}

/// One bounded GET with manual, policy-checked redirects. A new client per
/// request, closed (aborting the transfer) on cancellation.
final class ReleaseHttp {
  ReleaseHttp({
    HttpClient Function()? client,
    this.connectTimeout = const Duration(seconds: 15),
    this.idleTimeout = const Duration(seconds: 30),
  }) : _client = client ?? HttpClient.new;

  final HttpClient Function() _client;
  final Duration connectTimeout;
  final Duration idleTimeout;
  static const maxRedirects = 5;

  /// Calls [use] with the final response; the client is closed afterwards.
  Future<T> get<T>(
    Uri uri,
    CancelToken token,
    Future<T> Function(HttpClientResponse response) use, {
    int? rangeStart,
  }) async {
    HttpClient? active;
    try {
      final client = active = _client()
        ..connectionTimeout = connectTimeout
        ..idleTimeout = idleTimeout
        ..autoUncompress = false
        ..findProxy = null;
      unawaited(token.onCancel.then((_) => client.close(force: true)));
      for (var hop = 0; hop <= maxRedirects; hop++) {
        token.checkUpdate();
        if (!appUpdateUriAllowed(uri, redirected: hop > 0)) {
          throw const AppUpdateFailure(AppUpdateCode.redirect);
        }
        final request = await client.getUrl(uri).timeout(connectTimeout);
        request.followRedirects = false;
        request.headers.set(HttpHeaders.userAgentHeader, 'FinePost-updater');
        request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
        if (rangeStart != null && rangeStart > 0) {
          request.headers.set(HttpHeaders.rangeHeader, 'bytes=$rangeStart-');
        }
        final response = await request.close().timeout(idleTimeout);
        if (const {301, 302, 303, 307, 308}.contains(response.statusCode)) {
          final location = response.headers.value(HttpHeaders.locationHeader);
          await response.listen(null).cancel().timeout(idleTimeout);
          if (location == null ||
              RegExp(r'[\x00-\x20\x7f\\]').hasMatch(location)) {
            throw const AppUpdateFailure(AppUpdateCode.redirect);
          }
          final next = Uri.tryParse(location);
          if (next == null) {
            throw const AppUpdateFailure(AppUpdateCode.redirect);
          }
          uri = uri.resolveUri(next);
          continue;
        }
        return await use(response);
      }
      throw const AppUpdateFailure(AppUpdateCode.redirect);
    } on AppUpdateFailure {
      rethrow;
    } on FileSystemException {
      throw const AppUpdateFailure(AppUpdateCode.storage);
    } catch (_) {
      token.checkUpdate();
      throw const AppUpdateFailure(AppUpdateCode.network);
    } finally {
      active?.close(force: true);
    }
  }
}

/// The channel's latest manifest from GitHub Releases.
final class GithubUpdateFeed implements AppUpdateFeedClient {
  GithubUpdateFeed({ReleaseHttp? http}) : _http = http ?? ReleaseHttp();
  final ReleaseHttp _http;

  @override
  Future<Uint8List> fetch(String channel, CancelToken token) {
    if (!appUpdateChannels.contains(channel)) {
      throw const AppUpdateFailure(AppUpdateCode.channelMismatch);
    }
    return _http.get(
      Uri.parse(appUpdateManifestUrl.replaceAll('{channel}', channel)),
      token,
      (response) async {
        if (response.statusCode != 200) {
          throw const AppUpdateFailure(AppUpdateCode.http);
        }
        if (response.contentLength > appUpdateManifestMaxBytes) {
          throw const AppUpdateFailure(AppUpdateCode.size);
        }
        final bytes = BytesBuilder(copy: false);
        await for (final chunk in response.timeout(_http.idleTimeout)) {
          token.checkUpdate();
          if (bytes.length + chunk.length > appUpdateManifestMaxBytes) {
            throw const AppUpdateFailure(AppUpdateCode.size);
          }
          bytes.add(chunk);
        }
        return bytes.takeBytes();
      },
    );
  }
}

/// SHA-256 of a file, lower-case hex.
Future<String> sha256OfFile(String path) async {
  final hash = Sha256Stream();
  await for (final chunk in File(path).openRead()) {
    hash.add(chunk);
  }
  return hash.close();
}

final _cacheFile = RegExp(
  r'^finepost-[0-9.]{5,14}-(linux-x64\.tar\.gz|macos-arm64\.tar\.gz|windows-x64(-setup\.exe|\.zip))(\.part)?$',
);

/// Streams into the temporary update directory as a .part file, hashing on
/// the fly, resuming an interrupted `.part` with a Range request, and
/// renames it to its final name only when size and SHA-256 match.
final class GithubArtifactDownloader implements AppUpdateDownloader {
  GithubArtifactDownloader({ReleaseHttp? http, this.progressStep = 256 * 1024})
    : _http = http ?? ReleaseHttp();

  final ReleaseHttp _http;
  final int progressStep;

  @override
  Future<String> download(
    AppUpdateArtifact artifact, {
    required void Function(int received, int total) onProgress,
    required CancelToken token,
  }) async {
    token.checkUpdate();
    if (!_cacheFile.hasMatch(artifact.fileName) ||
        artifact.fileName.endsWith('.part')) {
      throw const AppUpdateFailure(AppUpdateCode.manifestInvalid);
    }
    final uri = Uri.tryParse(artifact.url);
    if (uri == null || !appUpdateUriAllowed(uri, redirected: false)) {
      throw const AppUpdateFailure(AppUpdateCode.redirect);
    }
    final directory = await updateDirectory();
    final target = File('${directory.path}/${artifact.fileName}');
    final part = File('${target.path}.part');
    try {
      await _removeOthers(directory, {
        artifact.fileName,
        '${artifact.fileName}.part',
      });
      if (await _isFile(target)) {
        if (await target.length() == artifact.size &&
            await sha256OfFile(target.path) == artifact.sha256) {
          token.checkUpdate();
          onProgress(artifact.size, artifact.size);
          token.checkUpdate();
          return target.path;
        }
        await target.delete();
      }
      await _removeLink(part);
      var offset = await _isFile(part) ? await part.length() : 0;
      if (offset >= artifact.size) {
        await part.delete();
        offset = 0;
      }
      final hash = Sha256Stream();
      await _http.get(uri, token, rangeStart: offset, (response) async {
        final range = response.headers.value(HttpHeaders.contentRangeHeader);
        if (offset > 0 &&
            response.statusCode == 206 &&
            range == 'bytes $offset-${artifact.size - 1}/${artifact.size}') {
          // Resumed.
        } else if (response.statusCode == 200) {
          offset = 0;
        } else {
          throw const AppUpdateFailure(AppUpdateCode.http);
        }
        if (response.contentLength >= 0 &&
            offset + response.contentLength != artifact.size) {
          throw const AppUpdateFailure(AppUpdateCode.size);
        }
        // Never open an existing cache path for writing. A partial can
        // be a hard link, or another instance may be resuming it.
        final staging = await directory.createTemp('.download-');
        final fresh = File('${staging.path}/${artifact.fileName}.part');
        var received = 0;
        var reported = offset;
        try {
          final file = await fresh.open(mode: FileMode.writeOnly);
          try {
            if (offset > 0) {
              await for (final chunk in part.openRead(0, offset)) {
                token.checkUpdate();
                hash.add(chunk);
                await file.writeFrom(chunk);
                received += chunk.length;
              }
              if (received != offset) {
                throw const AppUpdateFailure(AppUpdateCode.size);
              }
            }
            onProgress(received, artifact.size);
            await for (final chunk in response.timeout(_http.idleTimeout)) {
              token.checkUpdate();
              if (received + chunk.length > artifact.size) {
                received = 0;
                throw const AppUpdateFailure(AppUpdateCode.size);
              }
              hash.add(chunk);
              await file.writeFrom(chunk);
              received += chunk.length;
              if (received - reported >= progressStep) {
                reported = received;
                onProgress(received, artifact.size);
              }
            }
            await file.flush();
          } finally {
            await file.close();
          }
          if (received != artifact.size ||
              await fresh.length() != artifact.size) {
            throw const AppUpdateFailure(AppUpdateCode.size);
          }
          if (hash.close() != artifact.sha256) {
            if (await _isFile(part)) await part.delete();
            throw const AppUpdateFailure(AppUpdateCode.checksum);
          }
          onProgress(received, artifact.size);
          token.checkUpdate();
          await fresh.rename(target.path);
          if (await _isFile(part)) await part.delete();
        } finally {
          try {
            if (received > 0 &&
                received < artifact.size &&
                await _isFile(fresh)) {
              await fresh.rename(part.path);
            }
          } finally {
            await staging.delete(recursive: true);
          }
        }
      });
      return target.path;
    } on AppUpdateFailure {
      rethrow;
    } on FormatException {
      throw const AppUpdateFailure(AppUpdateCode.manifestInvalid);
    } on FileSystemException {
      throw const AppUpdateFailure(AppUpdateCode.storage);
    }
  }

  @override
  Future<void> clear() async {
    try {
      await _removeOthers(await updateDirectory(), const {});
    } on FileSystemException {
      throw const AppUpdateFailure(AppUpdateCode.storage);
    }
  }

  /// Old release files only: the cache holds one artifact at a time.
  static Future<void> _removeOthers(
    Directory directory,
    Set<String> keep,
  ) async {
    await for (final entry in directory.list(followLinks: false)) {
      final name = entry.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
      if (!keep.contains(name) && _cacheFile.hasMatch(name) && entry is File) {
        try {
          await entry.delete();
        } on FileSystemException {
          // Retried on the next download.
        }
      }
    }
  }

  static Future<bool> _isFile(File file) async =>
      await FileSystemEntity.type(file.path, followLinks: false) ==
      FileSystemEntityType.file;

  static Future<void> _removeLink(File file) async {
    final type = await FileSystemEntity.type(file.path, followLinks: false);
    if (type == FileSystemEntityType.link) await Link(file.path).delete();
    if (type != FileSystemEntityType.file &&
        type != FileSystemEntityType.notFound &&
        type != FileSystemEntityType.link) {
      throw const AppUpdateFailure(AppUpdateCode.storage);
    }
  }
}
