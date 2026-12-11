import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

const List<int> _md5Shifts = [
  7,
  12,
  17,
  22,
  7,
  12,
  17,
  22,
  7,
  12,
  17,
  22,
  7,
  12,
  17,
  22,
  5,
  9,
  14,
  20,
  5,
  9,
  14,
  20,
  5,
  9,
  14,
  20,
  5,
  9,
  14,
  20,
  4,
  11,
  16,
  23,
  4,
  11,
  16,
  23,
  4,
  11,
  16,
  23,
  4,
  11,
  16,
  23,
  6,
  10,
  15,
  21,
  6,
  10,
  15,
  21,
  6,
  10,
  15,
  21,
  6,
  10,
  15,
  21,
];

final Uint32List _md5Sine = Uint32List.fromList([
  for (var i = 0; i < 64; i++)
    (0x100000000 * math.sin((i + 1).toDouble()).abs()).floor(),
]);

/// Pure-Dart RFC 1321 MD5 for provider request signing.
///
/// MD5 is not collision resistant; this is not suitable for security or
/// password storage. All arithmetic on digest words is 32-bit.
Uint8List md5Bytes(List<int> input) {
  final source = Uint8List.fromList(input);
  final paddedLength = ((source.length + 8) ~/ 64 + 1) * 64;
  final message = Uint8List(paddedLength)..setRange(0, source.length, source);
  message[source.length] = 0x80;
  ByteData.view(
    message.buffer,
    paddedLength - 8,
    8,
  ).setUint64(0, source.length * 8, Endian.little);

  var a0 = 0x67452301;
  var b0 = 0xefcdab89;
  var c0 = 0x98badcfe;
  var d0 = 0x10325476;
  final data = ByteData.sublistView(message);
  for (var offset = 0; offset < paddedLength; offset += 64) {
    final words = List<int>.generate(
      16,
      (i) => data.getUint32(offset + i * 4, Endian.little),
    );
    var a = a0;
    var b = b0;
    var c = c0;
    var d = d0;
    for (var i = 0; i < 64; i++) {
      final int f;
      final int g;
      if (i < 16) {
        f = (b & c) | (~b & d);
        g = i;
      } else if (i < 32) {
        f = (d & b) | (~d & c);
        g = (5 * i + 1) % 16;
      } else if (i < 48) {
        f = b ^ c ^ d;
        g = (3 * i + 5) % 16;
      } else {
        f = c ^ (b | ~d);
        g = (7 * i) % 16;
      }
      final unsignedSum =
          (a & 0xffffffff) + (f & 0xffffffff) + _md5Sine[i] + words[g];
      final sum = unsignedSum & 0xffffffff;
      final rotated =
          ((sum << _md5Shifts[i]) & 0xffffffff) |
          (sum >>> (32 - _md5Shifts[i]));
      a = d;
      d = c;
      c = b;
      b = (b + rotated) & 0xffffffff;
    }
    a0 = (a0 + a) & 0xffffffff;
    b0 = (b0 + b) & 0xffffffff;
    c0 = (c0 + c) & 0xffffffff;
    d0 = (d0 + d) & 0xffffffff;
  }

  final output = ByteData(16);
  output.setUint32(0, a0, Endian.little);
  output.setUint32(4, b0, Endian.little);
  output.setUint32(8, c0, Endian.little);
  output.setUint32(12, d0, Endian.little);
  return output.buffer.asUint8List();
}

String md5Hex(String input) {
  final digest = md5Bytes(utf8.encode(input));
  return digest.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
}
