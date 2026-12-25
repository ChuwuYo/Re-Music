import 'dart:convert';
import 'dart:typed_data';

import 'package:bragimint/constants.dart';
import 'package:bragimint/services/lyrics/bounded_zlib.dart';

/// Pure Dart decoder for Kugou's KRC container format.
class KrcDecryptor {
  KrcDecryptor._();

  static final RegExp _whitespace = RegExp(r'\s+');
  static final List<int> _magicBytes = AppConstants.krcMagicHeader.codeUnits;

  static bool hasKrcHeader(List<int> bytes) {
    if (bytes.length < _magicBytes.length) return false;
    for (var i = 0; i < _magicBytes.length; i++) {
      if (bytes[i] != _magicBytes[i]) return false;
    }
    return true;
  }

  static String decryptBytes(List<int> bytes) {
    if (!hasKrcHeader(bytes)) {
      throw const FormatException('Invalid KRC magic header');
    }
    if (bytes.length == 4) {
      throw const FormatException('Empty KRC payload');
    }
    final xored = Uint8List(bytes.length - 4);
    for (var i = 0; i < xored.length; i++) {
      xored[i] =
          bytes[i + 4] ^
          AppConstants.krcDecryptKey[i % AppConstants.krcDecryptKey.length];
    }
    final List<int> decompressed;
    try {
      decompressed = boundedZlibDecode(xored);
    } on Object catch (error) {
      throw FormatException('Failed to decompress KRC payload: $error');
    }
    final text = utf8.decode(decompressed, allowMalformed: true);
    return text.startsWith('\uFEFF') ? text.substring(1) : text;
  }

  static String decryptBase64(String encoded) {
    final compact = encoded.replaceAll(_whitespace, '');
    return decryptBytes(base64.decode(base64.normalize(compact)));
  }
}
