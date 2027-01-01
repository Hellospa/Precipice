import 'package:flutter/material.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/utils/pcolors.dart';

/// 主界面左侧栏的三个入口。
enum AppSection { manager, dashboard, settings }

/// 登录后的左侧导航栏。
///
/// Manager / Dashboard 靠上，Settings 固定在底部；选中项用浅蓝灰圆角块标出。
class AppSidebar extends StatelessWidget {
  const AppSidebar({super.key, required this.selected, required this.onSelect});

  /// 当前选中的入口。
  final AppSection selected;

  /// 点击入口时回调。
  final ValueChanged<AppSection> onSelect;

  /// 侧边栏宽度。
  static const double width = 64;

  /// 单个入口的点击区域 / 高亮块大小。
  static const double itemSize = 44;

  /// 图标显示尺寸。
  static const double iconSize = 28;

  /// 选中项的浅蓝灰圆角背景。
  static const Color selectedColor = Color(0xFFD5E3E9);

  static const Key managerKey = ValueKey('sidebar-manager');
  static const Key dashboardKey = ValueKey('sidebar-dashboard');
  static const Key settingsKey = ValueKey('sidebar-settings');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      width: width,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.5),
        border: Border(
          right: BorderSide(color: PColors.brezze.withValues(alpha: 0.45)),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(2, 0),
          ),
        ],
      ),
      child: Column(
        children: [
          const SizedBox(height: 16),
          _SidebarItem(
            key: managerKey,
            iconPath: 'assets/images/sidebar/manager.png',
            label: l10n.sidebarManager,
            selected: selected == AppSection.manager,
            onTap: () => onSelect(AppSection.manager),
          ),
          const SizedBox(height: 8),
          _SidebarItem(
            key: dashboardKey,
            iconPath: 'assets/images/sidebar/dashboard.png',
            label: l10n.sidebarDashboard,
            selected: selected == AppSection.dashboard,
            onTap: () => onSelect(AppSection.dashboard),
          ),
          const Spacer(),
          _SidebarItem(
            key: settingsKey,
            iconPath: 'assets/images/sidebar/setting.png',
            label: l10n.sidebarSettings,
            selected: selected == AppSection.settings,
            onTap: () => onSelect(AppSection.settings),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _SidebarItem extends StatefulWidget {
  const _SidebarItem({
    super.key,
    required this.iconPath,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String iconPath;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_SidebarItem> createState() => _SidebarItemState();
}

class _SidebarItemState extends State<_SidebarItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    // 未选中项用选中色的同色系，只插值 alpha：白色叠在白色侧栏上看不出 hover，
    // 而从 Colors.transparent（透明黑）插值又会在进/出时闪一下灰。
    final background = widget.selected
        ? AppSidebar.selectedColor
        : AppSidebar.selectedColor.withValues(alpha: _hovered ? 0.5 : 0);
    return Tooltip(
      message: widget.label,
      waitDuration: const Duration(milliseconds: 400),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        color: Colors.white,
      ),
      textStyle: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: Color.fromARGB(197, 96, 125, 139),
      ),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) {
          setState(() {
            _hovered = true;
          });
        },
        onExit: (_) {
          setState(() {
            _hovered = false;
          });
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOut,
            width: AppSidebar.itemSize,
            height: AppSidebar.itemSize,
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(
              child: Image.asset(
                widget.iconPath,
                width: AppSidebar.iconSize,
                height: AppSidebar.iconSize,
                color: widget.selected
                    ? PColors.darkTextColor
                    : const Color.fromARGB(160, 39, 55, 63),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
