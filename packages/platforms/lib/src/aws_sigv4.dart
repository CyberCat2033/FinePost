import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// AWS Signature Version 4 signer for Cloudflare R2 S3-compatible requests
/// (`HEAD`, `PUT`, `DELETE`).
abstract final class AwsSigV4Signer {
  static const String emptyPayloadSha256 =
      'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855';

  static Map<String, String> signS3Request({
    required String method,
    required Uri uri,
    required String accessKeyId,
    required String secretAccessKey,
    String region = 'auto',
    String service = 's3',
    Uint8List? payloadBytes,
    String? payloadSha256,
    String? contentType,
    String? cacheControl,
    DateTime? now,
  }) {
    final payloadHash =
        payloadSha256 ??
        (payloadBytes == null || payloadBytes.isEmpty
            ? emptyPayloadSha256
            : sha256.convert(payloadBytes).toString());
    final utc = (now ?? DateTime.now()).toUtc();
    final iso = utc.toIso8601String();
    final timestamp =
        '${iso.substring(0, 19).replaceAll(RegExp(r'[-:]'), '')}Z';
    final date = timestamp.substring(0, 8);
    final scope = '$date/$region/$service/aws4_request';

    final canonicalHeadersMap = <String, String>{
      if (cacheControl != null && cacheControl.trim().isNotEmpty)
        'cache-control': cacheControl.trim(),
      if (contentType != null && contentType.trim().isNotEmpty)
        'content-type': contentType.trim(),
      'host': uri.authority.toLowerCase(),
      'x-amz-content-sha256': payloadHash,
      'x-amz-date': timestamp,
    };
    final sortedNames = canonicalHeadersMap.keys.toList()..sort();
    final signedHeaders = sortedNames.join(';');
    final canonicalHeaders = sortedNames
        .map((name) => '$name:${canonicalHeadersMap[name]}')
        .join('\n');

    final canonicalRequest = <String>[
      method.toUpperCase(),
      _canonicalUri(uri),
      _canonicalQuery(uri),
      canonicalHeaders,
      '',
      signedHeaders,
      payloadHash,
    ].join('\n');

    final requestHash = sha256.convert(utf8.encode(canonicalRequest));
    final stringToSign = 'AWS4-HMAC-SHA256\n$timestamp\n$scope\n$requestHash';

    List<int> signingKey = utf8.encode('AWS4$secretAccessKey');
    for (final part in <String>[date, region, service, 'aws4_request']) {
      signingKey = Hmac(sha256, signingKey).convert(utf8.encode(part)).bytes;
    }
    final signature = Hmac(
      sha256,
      signingKey,
    ).convert(utf8.encode(stringToSign)).toString();

    return <String, String>{
      if (cacheControl != null && cacheControl.trim().isNotEmpty)
        HttpHeaders.cacheControlHeader: cacheControl.trim(),
      if (contentType != null && contentType.trim().isNotEmpty)
        HttpHeaders.contentTypeHeader: contentType.trim(),
      'x-amz-content-sha256': payloadHash,
      'x-amz-date': timestamp,
      HttpHeaders.authorizationHeader:
          'AWS4-HMAC-SHA256 Credential=$accessKeyId/$scope, '
          'SignedHeaders=$signedHeaders, Signature=$signature',
    };
  }

  static String _canonicalUri(Uri uri) {
    if (uri.pathSegments.isEmpty) return '/';
    final encoded = uri.pathSegments.map(_awsUriEncode).join('/');
    return '/$encoded';
  }

  static String _canonicalQuery(Uri uri) {
    if (!uri.hasQuery || uri.queryParametersAll.isEmpty) return '';
    final pairs = <(String, String)>[];
    uri.queryParametersAll.forEach((key, values) {
      final encodedKey = _awsUriEncode(key);
      if (values.isEmpty) {
        pairs.add((encodedKey, ''));
      } else {
        for (final value in values) {
          pairs.add((encodedKey, _awsUriEncode(value)));
        }
      }
    });
    pairs.sort((a, b) {
      final keyCmp = a.$1.compareTo(b.$1);
      return keyCmp != 0 ? keyCmp : a.$2.compareTo(b.$2);
    });
    return pairs.map((pair) => '${pair.$1}=${pair.$2}').join('&');
  }

  static String _awsUriEncode(String value) {
    final bytes = utf8.encode(value);
    final buffer = StringBuffer();
    for (final byte in bytes) {
      final isUnreserved =
          (byte >= 0x41 && byte <= 0x5A) || // A-Z
          (byte >= 0x61 && byte <= 0x7A) || // a-z
          (byte >= 0x30 && byte <= 0x39) || // 0-9
          byte == 0x2D || // -
          byte == 0x5F || // _
          byte == 0x2E || // .
          byte == 0x7E; // ~
      if (isUnreserved) {
        buffer.writeCharCode(byte);
      } else {
        buffer.write('%');
        buffer.write(byte.toRadixString(16).toUpperCase().padLeft(2, '0'));
      }
    }
    return buffer.toString();
  }
}
