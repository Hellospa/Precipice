import 'package:flutter/material.dart';

/// 右键菜单项的类型。
enum TileMenuItemKind {
  /// 可点击的操作项。
  action,

  /// 只用于分组的标题，不可点击。
  header,

  /// 分割线。
  divider,
}

/// 右键菜单里的一项。
///
/// 用 [TileMenuItem.action] / [TileMenuItem.header] / [TileMenuItem.divider]
/// 构造，[showTileContextMenu] 负责渲染与派发回调。
class TileMenuItem {
  const TileMenuItem.action(
    this.label, {
    required this.onSelected,
    this.leading,
    this.trailing,
  }) : kind = TileMenuItemKind.action;

  const TileMenuItem.header(this.label)
    : kind = TileMenuItemKind.header,
      onSelected = null,
      leading = null,
      trailing = null;

  const TileMenuItem.divider()
    : label = '',
      kind = TileMenuItemKind.divider,
      onSelected = null,
      leading = null,
      trailing = null;

  final String label;
  final TileMenuItemKind kind;
  final VoidCallback? onSelected;

  /// 操作项左侧的图标（通常是同步模式的彩色圆点）。
  final Widget? leading;

  /// 操作项右侧的图标（例如当前项的对勾）。
  final Widget? trailing;
}

/// 在 [globalPosition]（全局坐标）处弹出右键菜单。
///
/// 用 [showMenu] 承载：自动处理屏幕边界收敛、上下翻转、滚动，以及点击外部
/// 或按 Esc 关闭，不需要自己算弹窗位置。
///
/// 注意：浏览器的原生右键菜单不会自己消失，需要在启动时调用
/// `BrowserContextMenu.disableContextMenu()`（见 main.dart）。
Future<void> showTileContextMenu(
  BuildContext context,
  Offset globalPosition,
  List<TileMenuItem> items,
) async {
  if (items.isEmpty) {
    return;
  }

  final overlay = Overlay.maybeOf(context)?.context.findRenderObject();
  if (overlay is! RenderBox || !overlay.attached) {
    return;
  }

  final selected = await showMenu<int>(
    context: context,
    color: Colors.white,
    elevation: 4,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    position: RelativeRect.fromRect(
      globalPosition & Size.zero,
      Offset.zero & overlay.size,
    ),
    items: <PopupMenuEntry<int>>[
      for (var index = 0; index < items.length; index++)
        _buildEntry(index, items[index]),
    ],
  );

  if (selected == null) {
    return;
  }
  // 分隔线/标题项不会返回 value，所以这里只会拿到操作项。
  items[selected].onSelected?.call();
}

PopupMenuEntry<int> _buildEntry(int index, TileMenuItem item) {
  switch (item.kind) {
    case TileMenuItemKind.divider:
      return const PopupMenuDivider(color: Colors.black12, height: 1);
    case TileMenuItemKind.header:
      return PopupMenuItem<int>(
        enabled: false,
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Text(
          item.label,
          style: const TextStyle(
            fontSize: 10,
            height: 1.0,
            color: Color.fromARGB(197, 147, 163, 170),
            fontFamily: 'FiraCode-Regular',
          ),
        ),
      );
    case TileMenuItemKind.action:
      return PopupMenuItem<int>(
        value: index,
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          spacing: 8,
          children: [
            ?item.leading,
            Flexible(
              child: Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'FiraCode-Regular',
                ),
              ),
            ),
            if (item.trailing != null) ...[const Spacer(), item.trailing!],
          ],
        ),
      );
  }
}
