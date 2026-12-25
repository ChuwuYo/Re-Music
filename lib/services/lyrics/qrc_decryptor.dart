import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:bragimint/constants.dart';
import 'package:bragimint/services/lyrics/bounded_zlib.dart';

/// QQ 音乐 QRC 歌词加解密器（自定义 3DES + zlib）。
///
/// 采用 QRC 非标准 S 盒（`sbox[1][23] == 15`、`sbox[3][53] == 10`）及对应密钥压缩偏移（`-27`）。
class QrcDecryptor {
  QrcDecryptor._();

  static const int _encrypt = 1;
  static const int _decrypt = 0;

  static final RegExp _hexPattern = RegExp(r'^[0-9a-fA-F]+$');

  static final List<Uint8List> _sboxes =
      [
            'e4d12fb83a6c59070f74e2d1a6cb953841e8d62bfc973a50fc8249175b3ea06d',
            'f18e6b34972dc05a3d47f28fc01a69b50e7ba4d158c6932fd8a13f42b67c05e9',
            'a09e63f51dc7b428d709346a285ecbf1d6498f30b12c5ae71ad069874fe3b52c',
            '7de3069a1285bc4fd8b56f03472c1ae9a690cb7df13e52843f06aad8945bc72e',
            '2c417ab6853fd0e9eb2c47d150fa3986421bad78f9c5630eb8c71e2d6f09a453',
            'c1af92680d34e75baf427c9561de0b389ef528c3704a1db6432c95fabe17608d',
            '4b2ef08d3c975a61d0b7491ae35c2f8614bdc37eaf6805926bd814a7950fe23c',
            'd2846fb1a93e50c71fd8a374c56b0e927b419ce206adf35821e74a8dfc90356b',
          ]
          .map(
            (s) => Uint8List.fromList([
              for (var i = 0; i < 64; i++) _hexNibble(s.codeUnitAt(i)),
            ]),
          )
          .toList();

  static final Uint8List _keyRoundShifts = _hexToBytes(
    '01010202020202020102020202020201',
  );
  static final Uint8List _keyPermC = _hexToBytes(
    '383028201810080039312921191109013a322a221a120a023b332b23',
  );
  static final Uint8List _keyPermD = _hexToBytes(
    '3e362e261e160e063d352d251d150d053c342c241c140c041b130b03',
  );
  static final Uint8List _keyCompression = _hexToBytes(
    '0d100a170004021b0e05140916120b0319070f061a130c0128331e242e361d27322c202f2b30263721342d2931231c1f',
  );
  static final Uint8List _pBox = _hexToBytes(
    '0f0613141c0b1b10000e161904111e090107170d1f1a0208120c1d05150a0318',
  );

  static final List<List<Uint8List>> _decryptSchedule = _tripleDesKeySetup(
    Uint8List.fromList(ascii.encode(AppConstants.qrcDecryptKey)),
    _decrypt,
  );
  static final List<List<Uint8List>> _encryptSchedule = _tripleDesKeySetup(
    Uint8List.fromList(ascii.encode(AppConstants.qrcDecryptKey)),
    _encrypt,
  );

  /// 检查字符串是否为非空、偶数长度的十六进制文本。
  static bool isHex(String value) =>
      value.isNotEmpty && value.length.isEven && _hexPattern.hasMatch(value);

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
      return utf8.decode(boundedZlibDecode(decrypted), allowMalformed: true);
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
    return encrypted
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join()
        .toUpperCase();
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

  static int _bitnum(Uint8List a, int b, int c) =>
      ((a[(b ~/ 32) * 4 + 3 - (b % 32) ~/ 8] >> (7 - b % 8)) & 1) << c;

  static int _bitnumIntR(int a, int b, int c) =>
      (((a & 0xFFFFFFFF) >>> (31 - b)) & 1) << c;

  static int _bitnumIntL(int a, int b, int c) => ((a << b) & 0x80000000) >>> c;

  static int _sboxBit(int a) => (a & 32) | ((a & 31) >>> 1) | ((a & 1) << 4);

  static (int, int) _initialPermutation(Uint8List data) {
    var s0 = 0;
    var s1 = 0;
    for (var i = 0; i < 32; i++) {
      final col = i & 7;
      final row = i >> 3;
      final src = 56 - col * 8 + row * 2;
      s0 |= _bitnum(data, src + 1, 31 - i);
      s1 |= _bitnum(data, src, 31 - i);
    }
    return (s0 & 0xFFFFFFFF, s1 & 0xFFFFFFFF);
  }

  static Uint8List _inversePermutation(int s0, int s1) {
    final data = Uint8List(8);
    const outIdx = [3, 2, 1, 0, 7, 6, 5, 4];
    for (var k = 0; k < 8; k++) {
      final b = 7 - k;
      var byte = 0;
      for (var pair = 0; pair < 4; pair++) {
        byte |= _bitnumIntR(s1, b + pair * 8, 7 - pair * 2);
        byte |= _bitnumIntR(s0, b + pair * 8, 6 - pair * 2);
      }
      data[outIdx[k]] = byte;
    }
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
    var out = 0;
    for (var i = 0; i < 32; i++) {
      out |= _bitnumIntL(sub, _pBox[i], i);
    }
    return out & 0xFFFFFFFF;
  }

  static Uint8List _crypt(Uint8List inputData, List<Uint8List> key) {
    var (s0, s1) = _initialPermutation(inputData);
    for (var i = 0; i < 15; i++) {
      final prevS1 = s1;
      s1 = (_f(s1, key[i]) ^ s0) & 0xFFFFFFFF;
      s0 = prevS1;
    }
    return _inversePermutation((_f(s1, key[15]) ^ s0) & 0xFFFFFFFF, s1);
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
    return mode == _encrypt
        ? [
            _keySchedule(k0, _encrypt),
            _keySchedule(k1, _decrypt),
            _keySchedule(k2, _encrypt),
          ]
        : [
            _keySchedule(k2, _decrypt),
            _keySchedule(k1, _encrypt),
            _keySchedule(k0, _decrypt),
          ];
  }

  static Uint8List _hexToBytes(String hex) => Uint8List.fromList([
    for (var i = 0; i < hex.length; i += 2)
      (_hexNibble(hex.codeUnitAt(i)) << 4) | _hexNibble(hex.codeUnitAt(i + 1)),
  ]);

  static int _hexNibble(int unit) {
    if (unit >= 0x30 && unit <= 0x39) return unit - 0x30;
    if (unit >= 0x41 && unit <= 0x46) return unit - 0x37;
    if (unit >= 0x61 && unit <= 0x66) return unit - 0x57;
    throw FormatException(
      'Invalid hexadecimal character: ${String.fromCharCode(unit)}',
    );
  }
}
