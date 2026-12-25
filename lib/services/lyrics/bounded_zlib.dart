import 'dart:io';
import 'dart:typed_data';

import 'package:bragimint/constants.dart';

/// Decompresses a zlib stream while capping total output to [maxOutputBytes]
/// to prevent decompression-bomb OOMs.
Uint8List boundedZlibDecode(
  List<int> bytes, {
  int maxOutputBytes = AppConstants.lyricTextMaxBytes,
}) {
  if (maxOutputBytes <= 0) {
    throw ArgumentError.value(
      maxOutputBytes,
      'maxOutputBytes',
      'Must be positive',
    );
  }
  final output = BytesBuilder(copy: false);
  var total = 0;
  final sink = _BoundedBytesSink((chunk) {
    total += chunk.length;
    if (total > maxOutputBytes) {
      throw FormatException(
        'Decompressed payload exceeds $maxOutputBytes bytes',
      );
    }
    output.add(chunk);
  });
  final inputSink = ZLibDecoder().startChunkedConversion(sink);
  const chunkSize = 8192;
  for (var offset = 0; offset < bytes.length; offset += chunkSize) {
    final end = offset + chunkSize < bytes.length
        ? offset + chunkSize
        : bytes.length;
    inputSink.addSlice(bytes, offset, end, false);
  }
  inputSink.close();
  return output.takeBytes();
}

final class _BoundedBytesSink implements Sink<List<int>> {
  _BoundedBytesSink(this._onChunk);

  final void Function(List<int> chunk) _onChunk;

  @override
  void add(List<int> data) => _onChunk(data);

  @override
  void close() {}
}
