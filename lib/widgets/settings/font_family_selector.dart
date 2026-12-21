import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../constants.dart';
import '../../l10n/app_localizations.dart';
import '../../providers/theme_provider.dart';
import '../common/selectable_card.dart';

/// 外观设置：界面字体选择（内置默认字体 + 系统已安装字体）。
class FontFamilySelector extends StatelessWidget {
  const FontFamilySelector({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final fontFamily = context.select<ThemeController, String?>(
      (controller) => controller.fontFamily,
    );
    final scheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.interfaceFont,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: AppConstants.spacingMediumSmall),
        SelectableCard(
          isSelected: false,
          hint: l10n.chooseFont,
          onTap: () => showDialog<void>(
            context: context,
            builder: (_) => const _FontPickerDialog(),
          ),
          child: Row(
            children: [
              Container(
                width: AppConstants.fontPreviewTileSize,
                height: AppConstants.fontPreviewTileSize,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(
                    AppConstants.borderRadiusMedium,
                  ),
                ),
                child: ExcludeSemantics(
                  child: Text(
                    'Aa',
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppConstants.spacingMedium),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      fontFamily ?? l10n.defaultFont,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: AppConstants.spacingExtraSmall),
                    Text(
                      l10n.fontPreviewSample,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (fontFamily != null) ...[
                const SizedBox(width: AppConstants.spacingSmall),
                TextButton(
                  onPressed: () =>
                      context.read<ThemeController>().setFontFamily(null),
                  child: Text(l10n.restoreDefaultFont),
                ),
              ],
              const SizedBox(width: AppConstants.spacingSmall),
              Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ],
    );
  }
}

class _FontPickerDialog extends StatefulWidget {
  const _FontPickerDialog();

  @override
  State<_FontPickerDialog> createState() => _FontPickerDialogState();
}

class _FontPickerDialogState extends State<_FontPickerDialog> {
  late final Future<List<String>> _fontsFuture;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _fontsFuture = context.read<ThemeController>().loadSystemFonts();
  }

  void _select(String? family) {
    context.read<ThemeController>().setFontFamily(family);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final controller = context.read<ThemeController>();
    final selected = context.select<ThemeController, String?>(
      (c) => c.fontFamily,
    );

    return AlertDialog(
      title: Text(l10n.chooseFont),
      content: SizedBox(
        width: AppConstants.fontPickerDialogWidth,
        height: AppConstants.fontPickerDialogHeight,
        child: Column(
          children: [
            TextField(
              autofocus: true,
              decoration: InputDecoration(
                isDense: true,
                prefixIcon: const Icon(Icons.search),
                hintText: l10n.searchFonts,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(
                    AppConstants.borderRadiusMedium,
                  ),
                ),
              ),
              onChanged: (value) => setState(() => _query = value),
            ),
            const SizedBox(height: AppConstants.spacingSmall),
            Expanded(
              child: FutureBuilder<List<String>>(
                future: _fontsFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final fonts = controller.filterFonts(
                    snapshot.data ?? const [],
                    _query,
                  );
                  final showDefault = _query.trim().isEmpty;
                  final offset = showDefault ? 1 : 0;
                  if (fonts.isEmpty && !showDefault) {
                    return Center(child: Text(l10n.noFontsFound));
                  }
                  return ListView.builder(
                    itemCount: fonts.length + offset,
                    itemBuilder: (context, index) {
                      if (showDefault && index == 0) {
                        return _FontTile(
                          label: l10n.defaultFont,
                          family: AppConstants.defaultFontFamily,
                          selected: selected == null,
                          onTap: () => _select(null),
                        );
                      }
                      final family = fonts[index - offset];
                      return _FontTile(
                        label: family,
                        family: family,
                        selected: selected == family,
                        onTap: () => _select(family),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
      ],
    );
  }
}

class _FontTile extends StatelessWidget {
  const _FontTile({
    required this.label,
    required this.family,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String family;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      selected: selected,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppConstants.borderRadiusMedium),
      ),
      title: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: family,
          fontFamilyFallback: const [AppConstants.defaultFontFamily],
        ),
      ),
      trailing: selected ? const Icon(Icons.check) : null,
      onTap: onTap,
    );
  }
}
