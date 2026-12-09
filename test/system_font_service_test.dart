import 'package:bragimint/constants.dart';
import 'package:bragimint/providers/theme_provider.dart';
import 'package:bragimint/services/system_font_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeFontService extends SystemFontService {
  _FakeFontService(this.results);

  final List<List<String>> results;
  int calls = 0;

  @override
  Future<List<String>> loadFamilies() async => results[calls++];
}

void main() {
  group('SystemFontService.parseFamilies', () {
    test('trims, drops blanks/vertical fonts/BOM, dedupes and sorts', () {
      final fonts = SystemFontService.parseFamilies(
        '\uFEFFSegoe UI\r\n  Arial \r\n\r\n@微软雅黑\r\n微软雅黑\r\narial\r\n',
      );
      expect(fonts, ['Arial', 'Segoe UI', '微软雅黑']);
    });

    test('filter is case-insensitive and ignores surrounding spaces', () {
      const fonts = ['Arial', 'Segoe UI', '微软雅黑'];
      expect(SystemFontService.filter(fonts, ' SEGOE '), ['Segoe UI']);
      expect(SystemFontService.filter(fonts, '雅黑'), ['微软雅黑']);
      expect(SystemFontService.filter(fonts, ''), fonts);
    });
  });

  group('ThemeController font family', () {
    test('normalizes blank and built-in names to default (null)', () {
      final controller = ThemeController();
      controller.setFontFamily('  Arial ');
      expect(controller.fontFamily, 'Arial');
      expect(controller.effectiveFontFamily, 'Arial');

      controller.setFontFamily('   ');
      expect(controller.fontFamily, isNull);
      expect(controller.effectiveFontFamily, AppConstants.defaultFontFamily);

      controller.setFontFamily(AppConstants.defaultFontFamily);
      expect(controller.fontFamily, isNull);
    });

    test('caches loaded fonts but retries after an empty result', () async {
      final service = _FakeFontService([
        const [],
        const ['Arial'],
      ]);
      final controller = ThemeController(fontService: service);

      expect(await controller.loadSystemFonts(), isEmpty);
      expect(await controller.loadSystemFonts(), ['Arial']);
      expect(await controller.loadSystemFonts(), ['Arial']);
      expect(service.calls, 2);
    });
  });
}
