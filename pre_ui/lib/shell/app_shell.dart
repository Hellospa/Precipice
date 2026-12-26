import 'package:flutter/material.dart';
import 'package:pre_ui/dashboard/dashboard_page.dart';
import 'package:pre_ui/manager/manager.dart';
import 'package:pre_ui/manager/manager_background.dart';
import 'package:pre_ui/settings/settings_page.dart';
import 'package:pre_ui/shell/app_sidebar.dart';
import 'package:pre_ui/utils/message_service.dart';

/// 登录后的主界面：左侧导航 + 内容区。
///
/// 用 [IndexedStack] 保留每个页面的状态：从 Manager 切到别的入口再回来，
/// 文件列表、版本选择和编辑内容都不会被重新创建。
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  AppSection _section = AppSection.manager;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // 背景放到最外层，侧边栏和三个页面共用同一张背景图。
          ManagerBackground(),
          Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppSidebar(
                selected: _section,
                onSelect: (section) {
                  setState(() {
                    _section = section;
                  });
                },
              ),
              Expanded(
                child: IndexedStack(
                  index: _section.index,
                  sizing: StackFit.expand,
                  children: [
                    const Manager(),
                    DashboardPage(
                      active: _section == AppSection.dashboard,
                      onOpenManager: () {
                        setState(() {
                          _section = AppSection.manager;
                        });
                      },
                    ),
                    SettingsPage(active: _section == AppSection.settings),
                  ],
                ),
              ),
            ],
          ),
          MessageStack(),
        ],
      ),
    );
  }
}
