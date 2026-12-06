import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:bragimint/constants.dart';

/// Pure Dart decoder for Kugou's KRC container format.
class KrcDecryptor {
  KrcDecryptor._();

  static bool hasKrcHeader(List<int> bytes) {
    if (bytes.length < 4) return false;
    return bytes[0] == 0x6b &&
        bytes[1] == 0x72 &&
        bytes[2] == 0x63 &&
        bytes[3] == 0x31;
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
      decompressed = zlib.decode(xored);
    } on Object catch (error) {
      throw FormatException('Failed to decompress KRC payload: $error');
    }
    final text = utf8.decode(decompressed, allowMalformed: true);
    return text.startsWith('\uFEFF') ? text.substring(1) : text;
  }

  static String decryptBase64(String encoded) {
    final compact = encoded.replaceAll(RegExp(r'\s+'), '');
    return decryptBytes(base64.decode(compact));
  }
}
