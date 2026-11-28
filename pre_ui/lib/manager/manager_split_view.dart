import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:pre_ui/l10n/app_localizations.dart';

/// Manager 左右两栏的可拖动分栏布局。
///
/// 左栏宽度 = 可用宽度（窗口宽度减去分隔条）× 当前比例；拖动中间的分隔条
/// 可以改比例，双击分隔条恢复默认的 5:2。两侧都有最小宽度限制，窗口再窄
/// 也不会把某一栏压没；窗口宽度变化时比例保持不变。
class ManagerSplitView extends StatefulWidget {
  const ManagerSplitView({
    super.key,
    required this.left,
    required this.right,
    this.initialRatio = defaultRatio,
    this.minLeftWidth = 360,
    this.minRightWidth = 180,
    this.onRatioChanged,
  });

  /// 左栏（文件管理）。
  final Widget left;

  /// 右栏（侧边面板，可放版本树等任意视图）。
  final Widget right;

  /// 初始比例：左栏占可用宽度的比例。只在创建时生效。
  final double initialRatio;

  /// 左栏最小宽度；窗口放不下时会按比例缩小。
  final double minLeftWidth;

  /// 右栏最小宽度；窗口放不下时会按比例缩小。
  final double minRightWidth;

  /// 拖动结束或双击复位后回调最终比例，供上层持久化。
  final ValueChanged<double>? onRatioChanged;

  /// 默认比例 5:2，与原来的 `Expanded(flex: 5)` / `Expanded(flex: 2)` 一致。
  static const double defaultRatio = 5 / 7;

  /// 分隔条宽度。
  static const double dividerWidth = 10;

  /// 分隔条的 key，方便测试和调试时定位。
  static const Key dividerKey = ValueKey('manager-split-divider');

  @override
  State<ManagerSplitView> createState() => _ManagerSplitViewState();
}

class _ManagerSplitViewState extends State<ManagerSplitView> {
  late double _ratio;
  bool _hovered = false;
  bool _dragging = false;

  /// 本次拖动的起点宽度与累计位移，避免一帧内收到多次 update 时丢掉增量。
  double _dragStartLeft = 0;
  double _dragDelta = 0;

  bool get _active => _hovered || _dragging;

  @override
  void initState() {
    super.initState();
    _ratio = _sanitizeRatio(widget.initialRatio);
  }

  /// 兜底：持久化的数据可能为空、损坏或超出范围。
  static double _sanitizeRatio(double ratio) {
    if (!ratio.isFinite) {
      return ManagerSplitView.defaultRatio;
    }
    return ratio.clamp(0.05, 0.95).toDouble();
  }

  /// 左栏的最小像素宽度。可用宽度不足 `2 * minLeftWidth` 时退化为一半。
  double _minLeft(double available) =>
      math.min(widget.minLeftWidth, available / 2);

  /// 右栏保留最小宽度后，左栏能取到的最大像素宽度。
  double _maxLeft(double available) =>
      available - math.min(widget.minRightWidth, available / 2);

  double _leftWidth(double available) {
    if (available <= 0) {
      return 0;
    }
    return (available * _ratio)
        .clamp(_minLeft(available), _maxLeft(available))
        .toDouble();
  }

  /// 拖动时把比例也夹在有效范围内，避免存下一个下次打开才暴露的极端值。
  void _onDragUpdate(double deltaX, double available) {
    if (available <= 0) {
      return;
    }
    _dragDelta += deltaX;
    final next = ((_dragStartLeft + _dragDelta) / available)
        .clamp(_minLeft(available) / available, _maxLeft(available) / available)
        .toDouble();
    if ((next - _ratio).abs() < 1e-6) {
      return;
    }
    setState(() {
      _ratio = next;
    });
  }

  void _startDrag(double leftWidth) {
    setState(() {
      _dragging = true;
      _dragStartLeft = leftWidth;
      _dragDelta = 0;
    });
  }

  void _endDrag() {
    if (!_dragging) {
      return;
    }
    setState(() {
      _dragging = false;
    });
    widget.onRatioChanged?.call(_ratio);
  }

  /// 双击恢复默认比例，方便调乱之后一键还原。
  void _resetRatio() {
    setState(() {
      _ratio = ManagerSplitView.defaultRatio;
    });
    widget.onRatioChanged?.call(_ratio);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // 正常界面里宽度一定是确定的；没有确定宽度时退回原来的 flex 布局。
        if (!constraints.hasBoundedWidth) {
          return Row(
            children: [
              Expanded(flex: 5, child: widget.left),
              Expanded(flex: 2, child: widget.right),
            ],
          );
        }
        final available = constraints.maxWidth - ManagerSplitView.dividerWidth;
        final leftWidth = _leftWidth(available);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: leftWidth, child: widget.left),
            _buildDivider(context, available, leftWidth),
            Expanded(child: widget.right),
          ],
        );
      },
    );
  }

  Widget _buildDivider(
    BuildContext context,
    double available,
    double leftWidth,
  ) {
    final active = _active;
    return Tooltip(
      message: AppLocalizations.of(context).managerSplitHint,
      waitDuration: const Duration(milliseconds: 400),
      preferBelow: false,
      verticalOffset: 24,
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
        cursor: SystemMouseCursors.resizeLeftRight,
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
          key: ManagerSplitView.dividerKey,
          behavior: HitTestBehavior.opaque,
          dragStartBehavior: DragStartBehavior.down,
          onHorizontalDragStart: (_) => _startDrag(leftWidth),
          onHorizontalDragUpdate: (details) =>
              _onDragUpdate(details.delta.dx, available),
          onHorizontalDragEnd: (_) => _endDrag(),
          onHorizontalDragCancel: _endDrag,
          onDoubleTap: _resetRatio,
          child: SizedBox(
            width: ManagerSplitView.dividerWidth,
            height: double.infinity,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              curve: Curves.easeOut,
              color: active
                  ? Colors.white.withValues(alpha: 0.16)
                  : Colors.transparent,
              child: Center(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  curve: Curves.easeOut,
                  width: active ? 6 : 3,
                  height: active ? 64 : 40,
                  decoration: BoxDecoration(
                    color: active
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(3),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.18),
                        blurRadius: 4,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
