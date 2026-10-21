import 'dart:math' as math;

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

/// 菜单出现 / 消失的动画时长。
const Duration _kMenuOpenDuration = Duration(milliseconds: 160);
const Duration _kMenuCloseDuration = Duration(milliseconds: 120);

/// 入场动画：透明度从 50% 到 100%，大小从 90% 到 100%。
const double _kMenuStartOpacity = 0.5;
const double _kMenuStartScale = 0.9;

/// 在 [globalPosition]（全局坐标）处弹出右键菜单。
///
/// 这里没有用 `showMenu`，而是自己的 [PopupRoute]：`showMenu` 只开放了时长和
/// 曲线，做不出「淡入 + 缩放」的入场动画。定位、点外部关闭、Esc 关闭这些行为
/// 与原实现保持一致。
///
/// 还需要在启动时调用 `BrowserContextMenu.disableContextMenu()`（见 main.dart），
/// 否则浏览器的原生右键菜单会盖在上面。
Future<void> showTileContextMenu(
  BuildContext context,
  Offset globalPosition,
  List<TileMenuItem> items,
) async {
  if (items.isEmpty) {
    return;
  }

  final selected = await Navigator.of(context).push<int>(
    _TileContextMenuRoute(
      anchor: globalPosition,
      items: items,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    ),
  );

  if (selected == null) {
    return;
  }
  // 分隔线/标题项不会返回 index，所以这里只会拿到操作项。
  items[selected].onSelected?.call();
}

/// 把菜单摆在鼠标位置、带「淡入 + 缩放」入场动画的路由。
class _TileContextMenuRoute extends PopupRoute<int> {
  _TileContextMenuRoute({
    required this.anchor,
    required this.items,
    required this.barrierLabel,
  }) : super(requestFocus: true);

  /// 菜单左上角对齐的全局坐标（鼠标位置）。
  final Offset anchor;
  final List<TileMenuItem> items;

  @override
  final String barrierLabel;

  @override
  Duration get transitionDuration => _kMenuOpenDuration;

  @override
  Duration get reverseTransitionDuration => _kMenuCloseDuration;

  @override
  bool get barrierDismissible => true;

  @override
  Color? get barrierColor => null;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return CustomSingleChildLayout(
      delegate: _TileContextMenuLayout(anchor: anchor),
      child: TileContextMenu(items: items),
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = animation.drive(CurveTween(curve: Curves.easeOutCubic));
    return FadeTransition(
      opacity: curved.drive(Tween<double>(begin: _kMenuStartOpacity, end: 1)),
      child: ScaleTransition(
        // 以菜单左上角（鼠标位置）为原点放大，像从鼠标处长出来。
        alignment: Alignment.topLeft,
        scale: curved.drive(Tween<double>(begin: _kMenuStartScale, end: 1)),
        child: child,
      ),
    );
  }
}

/// 把菜单放在鼠标位置，越界时收回屏幕内。
class _TileContextMenuLayout extends SingleChildLayoutDelegate {
  const _TileContextMenuLayout({required this.anchor});

  final Offset anchor;

  /// 与屏幕边缘至少留出的距离。
  static const double _margin = 8;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    // 让菜单用自己的固有尺寸，但不超过可用空间。
    return BoxConstraints.loose(constraints.biggest);
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final maxX = math.max(_margin, size.width - _margin - childSize.width);
    final maxY = math.max(_margin, size.height - _margin - childSize.height);
    return Offset(
      anchor.dx.clamp(_margin, maxX),
      anchor.dy.clamp(_margin, maxY),
    );
  }

  @override
  bool shouldRelayout(_TileContextMenuLayout oldDelegate) {
    return oldDelegate.anchor != anchor;
  }
}

/// 菜单本体：白色圆角面板 + 若干项。
///
/// 公开类型，方便测试里按类型定位它。
class TileContextMenu extends StatelessWidget {
  const TileContextMenu({super.key, required this.items});

  final List<TileMenuItem> items;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      elevation: 4,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 132, maxWidth: 280),
        child: IntrinsicWidth(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var index = 0; index < items.length; index++)
                  _buildEntry(context, index, items[index]),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEntry(BuildContext context, int index, TileMenuItem item) {
    switch (item.kind) {
      case TileMenuItemKind.divider:
        return const Divider(height: 9, thickness: 1, color: Color(0x1F000000));
      case TileMenuItemKind.header:
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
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
        return InkWell(
          onTap: () => Navigator.of(context).pop(index),
          child: SizedBox(
            height: 36,
            child: Padding(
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
                  if (item.trailing != null) ...[
                    const Spacer(),
                    item.trailing!,
                  ],
                ],
              ),
            ),
          ),
        );
    }
  }
}
