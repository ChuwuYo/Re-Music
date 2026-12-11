import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/lyrics_provider.dart';
import '../widgets/common/list_state.dart';
import '../widgets/lyrics/lyrics_bottom_panel.dart';
import '../widgets/lyrics/lyrics_control_panel.dart';
import '../widgets/lyrics/lyrics_empty_state.dart';
import '../widgets/lyrics/lyrics_item_card.dart';

class LyricsPage extends StatelessWidget {
  const LyricsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<LyricsProvider>(
      child: const LyricsBottomPanel(),
      builder: (context, provider, floatingPanel) {
        final items = provider.displayItems;
        return ListPageScaffold(
          listState: provider.listState,
          controlPanel: const LyricsControlPanel(),
          empty: const LyricsEmptyState(),
          noMatch: const LyricsNoMatchState(),
          itemCount: items.length,
          itemBuilder: (context, index) => LyricsItemCard(item: items[index]),
          floatingPanel: floatingPanel!,
        );
      },
    );
  }
}
