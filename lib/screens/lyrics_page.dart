import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../constants.dart';
import '../l10n/app_localizations.dart';
import '../providers/lyrics_provider.dart';
import '../widgets/common/list_state.dart';
import '../widgets/lyrics/lyrics_bottom_panel.dart';
import '../widgets/lyrics/lyrics_control_panel.dart';
import '../widgets/lyrics/lyrics_item_card.dart';

class LyricsPage extends StatelessWidget {
  const LyricsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Consumer<LyricsProvider>(
      child: const LyricsBottomPanel(),
      builder: (context, provider, floatingPanel) {
        final items = provider.displayItems;
        return ListPageScaffold(
          listState: provider.listState,
          controlPanel: const LyricsControlPanel(),
          empty: ListStateMessage(
            icon: Icons.lyrics_outlined,
            iconSize: AppConstants.iconSizeHuge,
            title: l10n.lyricsEmptyTitle,
            subtitle: l10n.lyricsEmptySubtitle,
          ),
          noMatch: ListStateMessage(
            icon: Icons.filter_alt_off_outlined,
            iconSize: AppConstants.iconSizeExtraLarge,
            title: l10n.lyricsNoMatchTitle,
            subtitle: l10n.lyricsNoMatchSubtitle,
          ),
          itemCount: items.length,
          itemBuilder: (context, index) => LyricsItemCard(item: items[index]),
          floatingPanel: floatingPanel!,
        );
      },
    );
  }
}
