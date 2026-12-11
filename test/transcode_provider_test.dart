import 'package:flutter_test/flutter_test.dart';
import 'package:bragimint/providers/transcode_provider.dart';

void main() {
  group('numeric setting input', () {
    test('accepts concurrency in range and rejects out-of-range values', () {
      final provider = TranscodeProvider();

      expect(provider.trySetConcurrency(' 4 '), isTrue);
      expect(provider.concurrency, 4);

      expect(provider.trySetConcurrency('0'), isFalse);
      expect(provider.trySetConcurrency('6'), isFalse);
      expect(provider.concurrency, 4);
    });
  });
}
