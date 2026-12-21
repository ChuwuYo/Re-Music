import 'package:flutter/material.dart';

import '../constants.dart';

/// 应用页面导航状态管理
/// 管理主页 / 设置页之间的切换，无需持久化
class NavigationController extends ChangeNotifier {
  AppPage _currentPage = AppPage.home;
  bool _sidebarExpanded = AppConstants.defaultSidebarExpanded;
  SettingsCategory? _requestedSettingsCategory;

  AppPage get currentPage => _currentPage;
  bool get sidebarExpanded => _sidebarExpanded;
  SettingsCategory? get requestedSettingsCategory => _requestedSettingsCategory;

  void navigateTo(AppPage page) {
    if (_currentPage == page) return;
    _currentPage = page;
    notifyListeners();
  }

  void navigateToSettings(SettingsCategory category) {
    _requestedSettingsCategory = category;
    _currentPage = AppPage.settings;
    notifyListeners();
  }

  SettingsCategory? consumeRequestedSettingsCategory() {
    final category = _requestedSettingsCategory;
    _requestedSettingsCategory = null;
    return category;
  }

  void setSidebarExpanded(bool expanded) {
    if (_sidebarExpanded == expanded) return;
    _sidebarExpanded = expanded;
    notifyListeners();
  }
}
