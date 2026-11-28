import 'package:flutter/material.dart';

/// Manager 侧边面板的通用外壳：半透明背景、标题栏和内容区。
///
/// 版本树只是其中一种内容。要放别的视图时，把 [child] 换成目标 widget，
/// 再用 [title] / [icon] / [actions] 描述这个视图的标题栏即可，例如：
///
/// ```dart
/// ManagerSidePanel(
///   title: '其他视图',
///   icon: const Icon(Icons.extension_outlined),
///   child: const OtherView(),
/// )
/// ```
///
/// [title] 为 null 时不渲染标题栏，适合自带标题的视图。
class ManagerSidePanel extends StatelessWidget {
  const ManagerSidePanel({
    super.key,
    required this.child,
    this.title,
    this.icon,
    this.actions = const [],
    this.padding = const EdgeInsets.all(4),
    this.color,
  });

  /// 面板内容，占满标题栏以下的全部高度。
  final Widget child;

  /// 面板标题；为 null 时不渲染标题栏。
  final String? title;

  /// 标题左侧的图标。
  final Widget? icon;

  /// 标题右侧的操作按钮，例如刷新。
  final List<Widget> actions;

  /// 内容区内边距。
  final EdgeInsetsGeometry padding;

  /// 面板背景色；默认半透明白，能透出 Manager 背景图。
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final title = this.title;
    return Container(
      color: color ?? Colors.white.withValues(alpha: 0.5),
      child: Padding(
        padding: padding,
        child: Column(
          children: [
            if (title != null)
              Row(
                children: [
                  ?icon,
                  Flexible(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  ...actions,
                ],
              ),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}
