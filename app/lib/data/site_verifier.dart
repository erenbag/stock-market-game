/// Verifies the signed manifest and the files it lists.
///
/// Mirrors the engine (`signing.py`, `publish.py::verify_site`). Pure Dart.
library;

import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:cryptography/cryptography.dart';

import 'schema.dart';

/// Published data does not match its signature, hashes or allowed file set.
class IntegrityException implements Exception {
  IntegrityException(this.message);
  final String message;
  @override
  String toString() => 'IntegrityException: $message';
}

/// Per-file size limit, compressed and decompressed (same as the engine).
const int maxFileBytes = 50 * 1024 * 1024;

const int _signatureLength = 64;
const int _publicKeyLength = 32;

/// The 14 small-order Ed25519 public key encodings (base64). Must equal the
/// engine's list; `test/fixtures/site/fixture.json` carries the same values.
const List<String> kSmallOrderKeys = [
  '7P////////////////////////////////////////8=',
  '7P///////////////////////////////////////38=',
  '7f////////////////////////////////////////8=',
  '7f///////////////////////////////////////38=',
  '7v////////////////////////////////////////8=',
  '7v///////////////////////////////////////38=',
  'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=',
  'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAIA=',
  'AQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=',
  'AQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAIA=',
  'JuiVj8KyJ7BFw/SJ8u+Y8NXfrAXTxjM5sTgCiG1T/AU=',
  'JuiVj8KyJ7BFw/SJ8u+Y8NXfrAXTxjM5sTgCiG1T/IU=',
  'xxdqcD1N2E+6PAt2DRBnDyogU/osOczGTsf9d5KsA/o=',
  'xxdqcD1N2E+6PAt2DRBnDyogU/osOczGTsf9d5KsA3o=',
];

const List<String> _fixedFiles = [
  'universe.json',
  'candles/1m.json.gz',
  'candles/1h.json.gz',
  'candles/1d.json.gz',
  'news.json',
  'corporate.json',
  'funds.json',
];

final RegExp _tickPath = RegExp(r'^ticks/[0-9]+\.json\.gz$');

bool _allowedPath(String rel) =>
    _fixedFiles.contains(rel) || _tickPath.hasMatch(rel);

/// Strict base64 (standard alphabet, padded, no whitespace inside).
Uint8List _strictBase64(String text, String what) {
  if (text.length % 4 != 0 ||
      !RegExp(r'^[A-Za-z0-9+/]*={0,2}$').hasMatch(text)) {
    throw IntegrityException('$what is not valid base64');
  }
  try {
    return base64.decode(text);
  } on FormatException {
    throw IntegrityException('$what is not valid base64');
  }
}

class SiteVerifier {
  /// Throws [IntegrityException] for a malformed or small-order key.
  factory SiteVerifier(String publicKeyBase64) {
    final text = publicKeyBase64.trim();
    final raw = _strictBase64(text, 'public key');
    if (raw.length != _publicKeyLength) {
      throw IntegrityException('public key must be 32 bytes');
    }
    if (kSmallOrderKeys.contains(base64.encode(raw))) {
      throw IntegrityException('public key is a small-order key');
    }
    return SiteVerifier._(SimplePublicKey(raw, type: KeyPairType.ed25519));
  }

  SiteVerifier._(this._key);

  final SimplePublicKey _key;

  /// [sigBytes] is the base64 text of the 64-byte signature over the raw
  /// [manifestBytes].
  Future<Manifest> verifyManifest(
    Uint8List manifestBytes,
    Uint8List sigBytes,
  ) async {
    final String sigText;
    try {
      sigText = utf8.decode(sigBytes).trim();
    } on FormatException {
      throw IntegrityException('signature is not text');
    }
    final sig = _strictBase64(sigText, 'signature');
    if (sig.length != _signatureLength) {
      throw IntegrityException('signature has the wrong length');
    }
    final bool valid;
    try {
      valid = await Ed25519().verify(
        manifestBytes,
        signature: Signature(sig, publicKey: _key),
      );
    } catch (_) {
      throw IntegrityException('signature could not be checked');
    }
    if (!valid) throw IntegrityException('signature does not match the manifest');
    try {
      return Manifest.fromJson(jsonDecode(utf8.decode(manifestBytes)));
    } on FormatException {
      throw IntegrityException('manifest is not valid JSON');
    }
  }

  /// Checks that [path] is allowed, listed in [m] and that [bytes] match its
  /// SHA-256.
  void verifyFile(Manifest m, String path, Uint8List bytes) {
    if (!_allowedPath(path)) {
      throw IntegrityException('path is not allowed: $path');
    }
    final expected = m.files[path];
    if (expected == null) {
      throw IntegrityException('file is not listed in the manifest: $path');
    }
    if (bytes.length > maxFileBytes) {
      throw IntegrityException('file is too large: $path');
    }
    if (crypto.sha256.convert(bytes).toString() != expected) {
      throw IntegrityException('file does not match its hash: $path');
    }
  }

  /// Set check of the engine's `verify_site`: every listed path is allowed,
  /// every required file and window file is listed, and no [presentPaths]
  /// entry is unlisted.
  void verifyComplete(Manifest m, Set<String> presentPaths) {
    for (final p in m.files.keys) {
      if (!_allowedPath(p)) {
        throw IntegrityException('manifest lists an invalid path: $p');
      }
    }
    final missing = <String>{
      ..._fixedFiles.where((f) => !m.files.containsKey(f)),
      ...m.windows.map((w) => w.path).where((p) => !m.files.containsKey(p)),
    };
    if (missing.isNotEmpty) {
      throw IntegrityException('manifest does not list required files: $missing');
    }
    final extra = presentPaths.where((p) => !m.files.containsKey(p)).toSet();
    if (extra.isNotEmpty) {
      throw IntegrityException('unlisted files present: $extra');
    }
  }
}

class _CapSink extends ByteConversionSinkBase {
  _CapSink(this.maxBytes);
  final int maxBytes;
  final BytesBuilder builder = BytesBuilder(copy: false);
  @override
  void add(List<int> chunk) {
    if (builder.length + chunk.length > maxBytes) {
      throw IntegrityException('decompressed file exceeds the size limit');
    }
    builder.add(chunk);
  }

  @override
  void close() {}
}

/// Gunzips [bytes] and decodes the UTF-8 JSON. Aborts as soon as the output
/// would exceed [maxFileBytes]. Throws [IntegrityException] on any failure.
Object? gunzipJson(Uint8List bytes, {int maxBytes = maxFileBytes}) {
  if (bytes.length > maxBytes) {
    throw IntegrityException('compressed file exceeds the size limit');
  }
  final sink = _CapSink(maxBytes);
  try {
    final input = gzip.decoder.startChunkedConversion(sink);
    const step = 64 * 1024;
    for (var i = 0; i < bytes.length; i += step) {
      final end = i + step < bytes.length ? i + step : bytes.length;
      input.add(Uint8List.sublistView(bytes, i, end));
    }
    input.close();
    return jsonDecode(utf8.decode(sink.builder.takeBytes()));
  } on IntegrityException {
    rethrow;
  } on FormatException {
    throw IntegrityException('file is not valid gzip JSON');
  } on Exception {
    throw IntegrityException('file is not valid gzip JSON');
  }
}
