import 'package:flutter/material.dart';

import '../../constants.dart';

/// UI and appearance preferences view of [AppConfigs].
class UiConfig {
  const UiConfig({
    this.locale = AppConstants.defaultLocale,
    this.themeMode = AppConstants.defaultThemeMode,
    this.themeHue = AppConstants.defaultThemeHue,
    this.fontFamily,
    this.sidebarExpanded = AppConstants.defaultSidebarExpanded,
    this.singleFileAddMode = AppConstants.defaultSingleFileAddMode,
    this.directoryAddMode = AppConstants.defaultDirectoryAddMode,
  });

  final String? locale;
  final ThemeMode themeMode;
  final int themeHue;
  final String? fontFamily;
  final bool sidebarExpanded;
  final FileAddMode singleFileAddMode;
  final FileAddMode directoryAddMode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UiConfig &&
          other.locale == locale &&
          other.themeMode == themeMode &&
          other.themeHue == themeHue &&
          other.fontFamily == fontFamily &&
          other.sidebarExpanded == sidebarExpanded &&
          other.singleFileAddMode == singleFileAddMode &&
          other.directoryAddMode == directoryAddMode;

  @override
  int get hashCode => Object.hash(
    locale,
    themeMode,
    themeHue,
    fontFamily,
    sidebarExpanded,
    singleFileAddMode,
    directoryAddMode,
  );
}
