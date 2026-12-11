import 'package:flutter/material.dart';

import '../../constants.dart';
import '../../l10n/app_localizations.dart';
import '../common/list_state.dart';

class LyricsEmptyState extends StatelessWidget {
  const LyricsEmptyState({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ListStateMessage(
      icon: Icons.lyrics_outlined,
      iconSize: AppConstants.iconSizeHuge,
      title: l10n.lyricsEmptyTitle,
      subtitle: l10n.lyricsEmptySubtitle,
    );
  }
}

class LyricsNoMatchState extends StatelessWidget {
  const LyricsNoMatchState({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ListStateMessage(
      icon: Icons.filter_alt_off_outlined,
      iconSize: AppConstants.iconSizeExtraLarge,
      title: l10n.lyricsNoMatchTitle,
      subtitle: l10n.lyricsNoMatchSubtitle,
    );
  }
}
