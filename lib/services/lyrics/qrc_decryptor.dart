import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:bragimint/constants.dart';

/// QQ 音乐 QRC 歌词加解密器（自定义 3DES + zlib）。
///
/// 遵循 `LDDC/core/decryptor/tripledes.py` 与 `WXRIW/QQMusicDecoder` 的精确位布局
/// （包含 QQ 音乐非标准 S 盒 `sbox[1][23] == 15`、`sbox[3][53] == 10` 及密钥压缩偏移 `-27`）。
class QrcDecryptor {
  QrcDecryptor._();

  static const int _encrypt = 1;
  static const int _decrypt = 0;

  static final RegExp _hexPattern = RegExp(r'^[0-9a-fA-F]+$');

  static const List<List<int>> _sboxes = [
    [
      14,
      4,
      13,
      1,
      2,
      15,
      11,
      8,
      3,
      10,
      6,
      12,
      5,
      9,
      0,
      7,
      0,
      15,
      7,
      4,
      14,
      2,
      13,
      1,
      10,
      6,
      12,
      11,
      9,
      5,
      3,
      8,
      4,
      1,
      14,
      8,
      13,
      6,
      2,
      11,
      15,
      12,
      9,
      7,
      3,
      10,
      5,
      0,
      15,
      12,
      8,
      2,
      4,
      9,
      1,
      7,
      5,
      11,
      3,
      14,
      10,
      0,
      6,
      13,
    ],
    [
      15,
      1,
      8,
      14,
      6,
      11,
      3,
      4,
      9,
      7,
      2,
      13,
      12,
      0,
      5,
      10,
      3,
      13,
      4,
      7,
      15,
      2,
      8,
      15,
      12,
      0,
      1,
      10,
      6,
      9,
      11,
      5,
      0,
      14,
      7,
      11,
      10,
      4,
      13,
      1,
      5,
      8,
      12,
      6,
      9,
      3,
      2,
      15,
      13,
      8,
      10,
      1,
      3,
      15,
      4,
      2,
      11,
      6,
      7,
      12,
      0,
      5,
      14,
      9,
    ],
    [
      10,
      0,
      9,
      14,
      6,
      3,
      15,
      5,
      1,
      13,
      12,
      7,
      11,
      4,
      2,
      8,
      13,
      7,
      0,
      9,
      3,
      4,
      6,
      10,
      2,
      8,
      5,
      14,
      12,
      11,
      15,
      1,
      13,
      6,
      4,
      9,
      8,
      15,
      3,
      0,
      11,
      1,
      2,
      12,
      5,
      10,
      14,
      7,
      1,
      10,
      13,
      0,
      6,
      9,
      8,
      7,
      4,
      15,
      14,
      3,
      11,
      5,
      2,
      12,
    ],
    [
      7,
      13,
      14,
      3,
      0,
      6,
      9,
      10,
      1,
      2,
      8,
      5,
      11,
      12,
      4,
      15,
      13,
      8,
      11,
      5,
      6,
      15,
      0,
      3,
      4,
      7,
      2,
      12,
      1,
      10,
      14,
      9,
      10,
      6,
      9,
      0,
      12,
      11,
      7,
      13,
      15,
      1,
      3,
      14,
      5,
      2,
      8,
      4,
      3,
      15,
      0,
      6,
      10,
      10,
      13,
      8,
      9,
      4,
      5,
      11,
      12,
      7,
      2,
      14,
    ],
    [
      2,
      12,
      4,
      1,
      7,
      10,
      11,
      6,
      8,
      5,
      3,
      15,
      13,
      0,
      14,
      9,
      14,
      11,
      2,
      12,
      4,
      7,
      13,
      1,
      5,
      0,
      15,
      10,
      3,
      9,
      8,
      6,
      4,
      2,
      1,
      11,
      10,
      13,
      7,
      8,
      15,
      9,
      12,
      5,
      6,
      3,
      0,
      14,
      11,
      8,
      12,
      7,
      1,
      14,
      2,
      13,
      6,
      15,
      0,
      9,
      10,
      4,
      5,
      3,
    ],
    [
      12,
      1,
      10,
      15,
      9,
      2,
      6,
      8,
      0,
      13,
      3,
      4,
      14,
      7,
      5,
      11,
      10,
      15,
      4,
      2,
      7,
      12,
      9,
      5,
      6,
      1,
      13,
      14,
      0,
      11,
      3,
      8,
      9,
      14,
      15,
      5,
      2,
      8,
      12,
      3,
      7,
      0,
      4,
      10,
      1,
      13,
      11,
      6,
      4,
      3,
      2,
      12,
      9,
      5,
      15,
      10,
      11,
      14,
      1,
      7,
      6,
      0,
      8,
      13,
    ],
    [
      4,
      11,
      2,
      14,
      15,
      0,
      8,
      13,
      3,
      12,
      9,
      7,
      5,
      10,
      6,
      1,
      13,
      0,
      11,
      7,
      4,
      9,
      1,
      10,
      14,
      3,
      5,
      12,
      2,
      15,
      8,
      6,
      1,
      4,
      11,
      13,
      12,
      3,
      7,
      14,
      10,
      15,
      6,
      8,
      0,
      5,
      9,
      2,
      6,
      11,
      13,
      8,
      1,
      4,
      10,
      7,
      9,
      5,
      0,
      15,
      14,
      2,
      3,
      12,
    ],
    [
      13,
      2,
      8,
      4,
      6,
      15,
      11,
      1,
      10,
      9,
      3,
      14,
      5,
      0,
      12,
      7,
      1,
      15,
      13,
      8,
      10,
      3,
      7,
      4,
      12,
      5,
      6,
      11,
      0,
      14,
      9,
      2,
      7,
      11,
      4,
      1,
      9,
      12,
      14,
      2,
      0,
      6,
      10,
      13,
      15,
      3,
      5,
      8,
      2,
      1,
      14,
      7,
      4,
      10,
      8,
      13,
      15,
      12,
      9,
      0,
      3,
      5,
      6,
      11,
    ],
  ];

  static const List<int> _keyRoundShifts = [
    1,
    1,
    2,
    2,
    2,
    2,
    2,
    2,
    1,
    2,
    2,
    2,
    2,
    2,
    2,
    1,
  ];

  static const List<int> _keyPermC = [
    56,
    48,
    40,
    32,
    24,
    16,
    8,
    0,
    57,
    49,
    41,
    33,
    25,
    17,
    9,
    1,
    58,
    50,
    42,
    34,
    26,
    18,
    10,
    2,
    59,
    51,
    43,
    35,
  ];

  static const List<int> _keyPermD = [
    62,
    54,
    46,
    38,
    30,
    22,
    14,
    6,
    61,
    53,
    45,
    37,
    29,
    21,
    13,
    5,
    60,
    52,
    44,
    36,
    28,
    20,
    12,
    4,
    27,
    19,
    11,
    3,
  ];

  static const List<int> _keyCompression = [
    13,
    16,
    10,
    23,
    0,
    4,
    2,
    27,
    14,
    5,
    20,
    9,
    22,
    18,
    11,
    3,
    25,
    7,
    15,
    6,
    26,
    19,
    12,
    1,
    40,
    51,
    30,
    36,
    46,
    54,
    29,
    39,
    50,
    44,
    32,
    47,
    43,
    48,
    38,
    55,
    33,
    52,
    45,
    41,
    49,
    35,
    28,
    31,
  ];

  static final List<List<Uint8List>> _decryptSchedule = _tripleDesKeySetup(
    Uint8List.fromList(ascii.encode(AppConstants.qrcDecryptKey)),
    _decrypt,
  );

  static final List<List<Uint8List>> _encryptSchedule = _tripleDesKeySetup(
    Uint8List.fromList(ascii.encode(AppConstants.qrcDecryptKey)),
    _encrypt,
  );

  /// 检查字符串是否为非空、偶数长度的十六进制文本。
  static bool isHex(String value) {
    return value.isNotEmpty &&
        value.length.isEven &&
        _hexPattern.hasMatch(value);
  }

  /// 将十六进制加密 QRC 载荷解密并 zlib 解压为 UTF-8 文本。
  static String decryptHex(String hexPayload) {
    final trimmed = hexPayload.trim();
    if (!isHex(trimmed)) {
      throw const FormatException(
        'QRC payload must be non-empty even-length hex',
      );
    }
    final encrypted = _hexToBytes(trimmed);
    if (encrypted.length % 8 != 0) {
      throw const FormatException(
        'QRC encrypted length must be a multiple of 8 bytes',
      );
    }
    final decrypted = _processBlocks(encrypted, _decryptSchedule);
    try {
      final inflated = zlib.decode(decrypted);
      return utf8.decode(inflated, allowMalformed: true);
    } on Object catch (error) {
      throw FormatException('Invalid QRC payload: $error');
    }
  }

  /// 将明文经 zlib 压缩与 QRC 3DES 加密后编码为大写十六进制（供测试与校验使用）。
  static String encryptToHex(String plainText) {
    final compressed = Uint8List.fromList(zlib.encode(utf8.encode(plainText)));
    final paddedLength = ((compressed.length + 7) ~/ 8) * 8;
    final padded = Uint8List(paddedLength == 0 ? 8 : paddedLength)
      ..setRange(0, compressed.length, compressed);
    final encrypted = _processBlocks(padded, _encryptSchedule);
    final buffer = StringBuffer();
    for (final byte in encrypted) {
      buffer.write(byte.toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString().toUpperCase();
  }

  static Uint8List _processBlocks(
    Uint8List input,
    List<List<Uint8List>> schedule,
  ) {
    final output = Uint8List(input.length);
    for (var offset = 0; offset < input.length; offset += 8) {
      var block = Uint8List.sublistView(input, offset, offset + 8);
      for (final stageKey in schedule) {
        block = _crypt(block, stageKey);
      }
      output.setRange(offset, offset + 8, block);
    }
    return output;
  }

  static int _bitnum(Uint8List a, int b, int c) {
    return ((a[(b ~/ 32) * 4 + 3 - (b % 32) ~/ 8] >> (7 - b % 8)) & 1) << c;
  }

  static int _bitnumIntR(int a, int b, int c) {
    return (((a & 0xFFFFFFFF) >>> (31 - b)) & 1) << c;
  }

  static int _bitnumIntL(int a, int b, int c) {
    return (((a << b) & 0x80000000) >>> c);
  }

  static int _sboxBit(int a) {
    return (a & 32) | ((a & 31) >>> 1) | ((a & 1) << 4);
  }

  static (int, int) _initialPermutation(Uint8List data) {
    final s0 =
        _bitnum(data, 57, 31) |
        _bitnum(data, 49, 30) |
        _bitnum(data, 41, 29) |
        _bitnum(data, 33, 28) |
        _bitnum(data, 25, 27) |
        _bitnum(data, 17, 26) |
        _bitnum(data, 9, 25) |
        _bitnum(data, 1, 24) |
        _bitnum(data, 59, 23) |
        _bitnum(data, 51, 22) |
        _bitnum(data, 43, 21) |
        _bitnum(data, 35, 20) |
        _bitnum(data, 27, 19) |
        _bitnum(data, 19, 18) |
        _bitnum(data, 11, 17) |
        _bitnum(data, 3, 16) |
        _bitnum(data, 61, 15) |
        _bitnum(data, 53, 14) |
        _bitnum(data, 45, 13) |
        _bitnum(data, 37, 12) |
        _bitnum(data, 29, 11) |
        _bitnum(data, 21, 10) |
        _bitnum(data, 13, 9) |
        _bitnum(data, 5, 8) |
        _bitnum(data, 63, 7) |
        _bitnum(data, 55, 6) |
        _bitnum(data, 47, 5) |
        _bitnum(data, 39, 4) |
        _bitnum(data, 31, 3) |
        _bitnum(data, 23, 2) |
        _bitnum(data, 15, 1) |
        _bitnum(data, 7, 0);

    final s1 =
        _bitnum(data, 56, 31) |
        _bitnum(data, 48, 30) |
        _bitnum(data, 40, 29) |
        _bitnum(data, 32, 28) |
        _bitnum(data, 24, 27) |
        _bitnum(data, 16, 26) |
        _bitnum(data, 8, 25) |
        _bitnum(data, 0, 24) |
        _bitnum(data, 58, 23) |
        _bitnum(data, 50, 22) |
        _bitnum(data, 42, 21) |
        _bitnum(data, 34, 20) |
        _bitnum(data, 26, 19) |
        _bitnum(data, 18, 18) |
        _bitnum(data, 10, 17) |
        _bitnum(data, 2, 16) |
        _bitnum(data, 60, 15) |
        _bitnum(data, 52, 14) |
        _bitnum(data, 44, 13) |
        _bitnum(data, 36, 12) |
        _bitnum(data, 28, 11) |
        _bitnum(data, 20, 10) |
        _bitnum(data, 12, 9) |
        _bitnum(data, 4, 8) |
        _bitnum(data, 62, 7) |
        _bitnum(data, 54, 6) |
        _bitnum(data, 46, 5) |
        _bitnum(data, 38, 4) |
        _bitnum(data, 30, 3) |
        _bitnum(data, 22, 2) |
        _bitnum(data, 14, 1) |
        _bitnum(data, 6, 0);

    return (s0 & 0xFFFFFFFF, s1 & 0xFFFFFFFF);
  }

  static Uint8List _inversePermutation(int s0, int s1) {
    final data = Uint8List(8);
    data[3] =
        _bitnumIntR(s1, 7, 7) |
        _bitnumIntR(s0, 7, 6) |
        _bitnumIntR(s1, 15, 5) |
        _bitnumIntR(s0, 15, 4) |
        _bitnumIntR(s1, 23, 3) |
        _bitnumIntR(s0, 23, 2) |
        _bitnumIntR(s1, 31, 1) |
        _bitnumIntR(s0, 31, 0);
    data[2] =
        _bitnumIntR(s1, 6, 7) |
        _bitnumIntR(s0, 6, 6) |
        _bitnumIntR(s1, 14, 5) |
        _bitnumIntR(s0, 14, 4) |
        _bitnumIntR(s1, 22, 3) |
        _bitnumIntR(s0, 22, 2) |
        _bitnumIntR(s1, 30, 1) |
        _bitnumIntR(s0, 30, 0);
    data[1] =
        _bitnumIntR(s1, 5, 7) |
        _bitnumIntR(s0, 5, 6) |
        _bitnumIntR(s1, 13, 5) |
        _bitnumIntR(s0, 13, 4) |
        _bitnumIntR(s1, 21, 3) |
        _bitnumIntR(s0, 21, 2) |
        _bitnumIntR(s1, 29, 1) |
        _bitnumIntR(s0, 29, 0);
    data[0] =
        _bitnumIntR(s1, 4, 7) |
        _bitnumIntR(s0, 4, 6) |
        _bitnumIntR(s1, 12, 5) |
        _bitnumIntR(s0, 12, 4) |
        _bitnumIntR(s1, 20, 3) |
        _bitnumIntR(s0, 20, 2) |
        _bitnumIntR(s1, 28, 1) |
        _bitnumIntR(s0, 28, 0);
    data[7] =
        _bitnumIntR(s1, 3, 7) |
        _bitnumIntR(s0, 3, 6) |
        _bitnumIntR(s1, 11, 5) |
        _bitnumIntR(s0, 11, 4) |
        _bitnumIntR(s1, 19, 3) |
        _bitnumIntR(s0, 19, 2) |
        _bitnumIntR(s1, 27, 1) |
        _bitnumIntR(s0, 27, 0);
    data[6] =
        _bitnumIntR(s1, 2, 7) |
        _bitnumIntR(s0, 2, 6) |
        _bitnumIntR(s1, 10, 5) |
        _bitnumIntR(s0, 10, 4) |
        _bitnumIntR(s1, 18, 3) |
        _bitnumIntR(s0, 18, 2) |
        _bitnumIntR(s1, 26, 1) |
        _bitnumIntR(s0, 26, 0);
    data[5] =
        _bitnumIntR(s1, 1, 7) |
        _bitnumIntR(s0, 1, 6) |
        _bitnumIntR(s1, 9, 5) |
        _bitnumIntR(s0, 9, 4) |
        _bitnumIntR(s1, 17, 3) |
        _bitnumIntR(s0, 17, 2) |
        _bitnumIntR(s1, 25, 1) |
        _bitnumIntR(s0, 25, 0);
    data[4] =
        _bitnumIntR(s1, 0, 7) |
        _bitnumIntR(s0, 0, 6) |
        _bitnumIntR(s1, 8, 5) |
        _bitnumIntR(s0, 8, 4) |
        _bitnumIntR(s1, 16, 3) |
        _bitnumIntR(s0, 16, 2) |
        _bitnumIntR(s1, 24, 1) |
        _bitnumIntR(s0, 24, 0);
    return data;
  }

  static int _f(int state, Uint8List key) {
    final u = state & 0xFFFFFFFF;
    final t1 =
        (_bitnumIntL(u, 31, 0) |
            ((u & 0xF0000000) >>> 1) |
            _bitnumIntL(u, 4, 5) |
            _bitnumIntL(u, 3, 6) |
            ((u & 0x0F000000) >>> 3) |
            _bitnumIntL(u, 8, 11) |
            _bitnumIntL(u, 7, 12) |
            ((u & 0x00F00000) >>> 5) |
            _bitnumIntL(u, 12, 17) |
            _bitnumIntL(u, 11, 18) |
            ((u & 0x000F0000) >>> 7) |
            _bitnumIntL(u, 16, 23)) &
        0xFFFFFFFF;

    final t2 =
        (_bitnumIntL(u, 15, 0) |
            ((u & 0x0000F000) << 15) |
            _bitnumIntL(u, 20, 5) |
            _bitnumIntL(u, 19, 6) |
            ((u & 0x00000F00) << 13) |
            _bitnumIntL(u, 24, 11) |
            _bitnumIntL(u, 23, 12) |
            ((u & 0x000000F0) << 11) |
            _bitnumIntL(u, 28, 17) |
            _bitnumIntL(u, 27, 18) |
            ((u & 0x0000000F) << 9) |
            _bitnumIntL(u, 0, 23)) &
        0xFFFFFFFF;

    final l0 = ((t1 >>> 24) & 0xFF) ^ key[0];
    final l1 = ((t1 >>> 16) & 0xFF) ^ key[1];
    final l2 = ((t1 >>> 8) & 0xFF) ^ key[2];
    final l3 = ((t2 >>> 24) & 0xFF) ^ key[3];
    final l4 = ((t2 >>> 16) & 0xFF) ^ key[4];
    final l5 = ((t2 >>> 8) & 0xFF) ^ key[5];

    final sub =
        ((_sboxes[0][_sboxBit(l0 >>> 2)] << 28) |
            (_sboxes[1][_sboxBit(((l0 & 0x03) << 4) | (l1 >>> 4))] << 24) |
            (_sboxes[2][_sboxBit(((l1 & 0x0F) << 2) | (l2 >>> 6))] << 20) |
            (_sboxes[3][_sboxBit(l2 & 0x3F)] << 16) |
            (_sboxes[4][_sboxBit(l3 >>> 2)] << 12) |
            (_sboxes[5][_sboxBit(((l3 & 0x03) << 4) | (l4 >>> 4))] << 8) |
            (_sboxes[6][_sboxBit(((l4 & 0x0F) << 2) | (l5 >>> 6))] << 4) |
            _sboxes[7][_sboxBit(l5 & 0x3F)]) &
        0xFFFFFFFF;

    return (_bitnumIntL(sub, 15, 0) |
            _bitnumIntL(sub, 6, 1) |
            _bitnumIntL(sub, 19, 2) |
            _bitnumIntL(sub, 20, 3) |
            _bitnumIntL(sub, 28, 4) |
            _bitnumIntL(sub, 11, 5) |
            _bitnumIntL(sub, 27, 6) |
            _bitnumIntL(sub, 16, 7) |
            _bitnumIntL(sub, 0, 8) |
            _bitnumIntL(sub, 14, 9) |
            _bitnumIntL(sub, 22, 10) |
            _bitnumIntL(sub, 25, 11) |
            _bitnumIntL(sub, 4, 12) |
            _bitnumIntL(sub, 17, 13) |
            _bitnumIntL(sub, 30, 14) |
            _bitnumIntL(sub, 9, 15) |
            _bitnumIntL(sub, 1, 16) |
            _bitnumIntL(sub, 7, 17) |
            _bitnumIntL(sub, 23, 18) |
            _bitnumIntL(sub, 13, 19) |
            _bitnumIntL(sub, 31, 20) |
            _bitnumIntL(sub, 26, 21) |
            _bitnumIntL(sub, 2, 22) |
            _bitnumIntL(sub, 8, 23) |
            _bitnumIntL(sub, 18, 24) |
            _bitnumIntL(sub, 12, 25) |
            _bitnumIntL(sub, 29, 26) |
            _bitnumIntL(sub, 5, 27) |
            _bitnumIntL(sub, 21, 28) |
            _bitnumIntL(sub, 10, 29) |
            _bitnumIntL(sub, 3, 30) |
            _bitnumIntL(sub, 24, 31)) &
        0xFFFFFFFF;
  }

  static Uint8List _crypt(Uint8List inputData, List<Uint8List> key) {
    var (s0, s1) = _initialPermutation(inputData);
    for (var i = 0; i < 15; i++) {
      final prevS1 = s1;
      s1 = (_f(s1, key[i]) ^ s0) & 0xFFFFFFFF;
      s0 = prevS1;
    }
    s0 = (_f(s1, key[15]) ^ s0) & 0xFFFFFFFF;
    return _inversePermutation(s0, s1);
  }

  static List<Uint8List> _keySchedule(Uint8List key, int mode) {
    final schedule = List<Uint8List>.generate(16, (_) => Uint8List(6));
    var c = 0;
    var d = 0;
    for (var i = 0; i < 28; i++) {
      c |= _bitnum(key, _keyPermC[i], 31 - i);
      d |= _bitnum(key, _keyPermD[i], 31 - i);
    }
    c &= 0xFFFFFFFF;
    d &= 0xFFFFFFFF;

    for (var i = 0; i < 16; i++) {
      final shift = _keyRoundShifts[i];
      c = ((c << shift) | (c >>> (28 - shift))) & 0xFFFFFFF0;
      d = ((d << shift) | (d >>> (28 - shift))) & 0xFFFFFFF0;

      final target = mode == _decrypt ? 15 - i : i;
      for (var j = 0; j < 24; j++) {
        schedule[target][j ~/ 8] |= _bitnumIntR(
          c,
          _keyCompression[j],
          7 - (j % 8),
        );
      }
      for (var j = 24; j < 48; j++) {
        schedule[target][j ~/ 8] |= _bitnumIntR(
          d,
          _keyCompression[j] - 27,
          7 - (j % 8),
        );
      }
    }
    return schedule;
  }

  static List<List<Uint8List>> _tripleDesKeySetup(Uint8List key, int mode) {
    final k0 = Uint8List.sublistView(key, 0, 8);
    final k1 = Uint8List.sublistView(key, 8, 16);
    final k2 = Uint8List.sublistView(key, 16, 24);
    if (mode == _encrypt) {
      return [
        _keySchedule(k0, _encrypt),
        _keySchedule(k1, _decrypt),
        _keySchedule(k2, _encrypt),
      ];
    }
    return [
      _keySchedule(k2, _decrypt),
      _keySchedule(k1, _encrypt),
      _keySchedule(k0, _decrypt),
    ];
  }

  static Uint8List _hexToBytes(String hex) {
    final bytes = Uint8List(hex.length ~/ 2);
    for (var i = 0; i < bytes.length; i++) {
      final hi = _hexNibble(hex.codeUnitAt(i * 2));
      final lo = _hexNibble(hex.codeUnitAt(i * 2 + 1));
      bytes[i] = (hi << 4) | lo;
    }
    return bytes;
  }

  static int _hexNibble(int unit) {
    if (unit >= 0x30 && unit <= 0x39) return unit - 0x30;
    if (unit >= 0x41 && unit <= 0x46) return unit - 0x37;
    if (unit >= 0x61 && unit <= 0x66) return unit - 0x57;
    throw FormatException(
      'Invalid hexadecimal character: ${String.fromCharCode(unit)}',
    );
  }
}
