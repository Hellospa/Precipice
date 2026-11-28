import 'package:flutter/material.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/shell/placeholder_page.dart';

/// 仪表盘入口对应的页面；统计内容之后再补。
class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PlaceholderPage(
      iconPath: 'assets/images/sidebar/dashboard.png',
      title: l10n.sidebarDashboard,
      message: l10n.dashboardPlaceholder,
    );
  }
}
