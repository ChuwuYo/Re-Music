import 'package:flutter_test/flutter_test.dart';
import 'package:bragimint/constants.dart';
import 'package:bragimint/providers/audio_provider.dart';

void main() {
  group('artist separator selection', () {
    test('clicking an unselected separator makes it the active one', () {
      final provider = AudioProvider();
      expect(provider.artistSeparator, AppConstants.defaultArtistSeparator);

      provider.toggleArtistSeparator(';');

      expect(provider.allowedArtistSeparators, [';', '_']);
      expect(provider.artistSeparator, ';');
    });

    test('clicking a selected non-active separator promotes it to active', () {
      final provider = AudioProvider();
      provider.toggleArtistSeparator(';');
      provider.toggleArtistSeparator(',');

      expect(provider.allowedArtistSeparators, [',', ';', '_']);
      expect(provider.artistSeparator, ',');

      provider.toggleArtistSeparator(';');

      expect(provider.allowedArtistSeparators, [';', ',', '_']);
      expect(provider.artistSeparator, ';');
    });

    test('clicking the active separator removes it and promotes the next', () {
      final provider = AudioProvider();
      provider.toggleArtistSeparator(';');

      provider.toggleArtistSeparator(';');

      expect(provider.allowedArtistSeparators, ['_']);
      expect(provider.artistSeparator, '_');
    });

    test('the last remaining separator cannot be removed', () {
      final provider = AudioProvider();

      provider.toggleArtistSeparator('_');

      expect(provider.allowedArtistSeparators, ['_']);
      expect(provider.artistSeparator, '_');
    });
  });

  group('artist split delimiters', () {
    test('adds, removes, and resets custom split delimiters', () {
      final provider = AudioProvider();
      expect(
        provider.artistSplitDelimiters,
        AppConstants.defaultArtistSplitDelimiters,
      );
      expect(provider.isDefaultArtistSplitDelimiters, isTrue);

      expect(provider.addArtistSplitDelimiter('feat.'), isTrue);
      expect(provider.artistSplitDelimiters, [
        ...AppConstants.defaultArtistSplitDelimiters,
        'feat.',
      ]);
      expect(provider.isDefaultArtistSplitDelimiters, isFalse);

      // Duplicate, blank, and zero-width entries are rejected.
      expect(provider.addArtistSplitDelimiter('feat.'), isFalse);
      expect(provider.addArtistSplitDelimiter('   '), isFalse);
      expect(provider.addArtistSplitDelimiter('\u200B'), isFalse);
      expect(provider.addArtistSplitDelimiter('a\uFEFFb'), isFalse);

      provider.removeArtistSplitDelimiter('feat.');
      expect(
        provider.artistSplitDelimiters,
        AppConstants.defaultArtistSplitDelimiters,
      );

      provider.setArtistSplitDelimiters(const []);
      expect(provider.artistSplitDelimiters, isEmpty);

      provider.resetArtistSplitDelimiters();
      expect(
        provider.artistSplitDelimiters,
        AppConstants.defaultArtistSplitDelimiters,
      );
      expect(provider.isDefaultArtistSplitDelimiters, isTrue);
    });

    test('updates maxArtistsInFileName and artistOverflowSuffix safely', () {
      final provider = AudioProvider();
      expect(
        provider.maxArtistsInFileName,
        AppConstants.defaultMaxArtistsInFileName,
      );
      expect(
        provider.artistOverflowSuffix,
        AppConstants.defaultArtistOverflowSuffix,
      );

      provider.setMaxArtistsInFileName(3);
      expect(provider.maxArtistsInFileName, 3);

      provider.setMaxArtistsInFileName(0);
      expect(provider.maxArtistsInFileName, 0);

      provider.setMaxArtistsInFileName(-1);
      expect(provider.maxArtistsInFileName, 0);

      provider.setArtistOverflowSuffix('等');
      expect(provider.artistOverflowSuffix, '等');

      provider.setArtistOverflowSuffix('et al.');
      expect(provider.artistOverflowSuffix, 'et al.');

      provider.setArtistOverflowSuffix('');
      expect(provider.artistOverflowSuffix, '');

      // Rejects invalid filename characters.
      provider.setArtistOverflowSuffix('/');
      expect(provider.artistOverflowSuffix, '');
    });
  });
}
