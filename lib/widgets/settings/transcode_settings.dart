import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../constants.dart';
import '../../l10n/app_localizations.dart';
import '../../providers/transcode_provider.dart';
import '../common/setting_item_header.dart';

class TranscodeSettings extends StatelessWidget {
  const TranscodeSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.watch<TranscodeProvider>();
    final readProvider = context.read<TranscodeProvider>();
    final bodyStyle = Theme.of(
      context,
    ).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w500);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SettingItemHeader(
          title: l10n.transcodeAllowFormatOnly,
          helpText: l10n.transcodeAllowFormatOnlySubtitle,
          titleStyle: bodyStyle,
          trailing: Switch.adaptive(
            value: provider.allowFormatOnlyConversion,
            onChanged: readProvider.setAllowFormatOnlyConversion,
          ),
        ),
        const SizedBox(height: AppConstants.spacingMedium),
        SettingItemHeader(
          title: l10n.transcodeEnableDither,
          helpText: l10n.transcodeEnableDitherSubtitle,
          titleStyle: bodyStyle,
          trailing: Switch.adaptive(
            value: provider.enableDither,
            onChanged: readProvider.setEnableDither,
          ),
        ),
      ],
    );
  }
}
