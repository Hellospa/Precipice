// 暂时弃用

import 'dart:math' as math;
import 'dart:ui' show ImageFilter, lerpDouble;

import 'package:flutter/material.dart';

/// 融球（gooey）效果的列表转换指示器。
///
/// [items] 直接作为 PageView 的页面内容；左侧竖直排列一排小圆点
/// （默认每颗直径 4 逻辑像素）。高亮球跟随 PageView 的滚动位置
/// 上下流动，与途经的圆点“融化”成一体，形成液态过渡效果。
///
/// 布局分两种模式：
/// - **铺满模式**：父级同时给出有界宽高（如放在 `Expanded` 里），
///   PageView 填满可用空间，指示器占满高度、圆点竖直居中。
/// - **紧凑模式**：父级宽度或高度无界（如直接放在工具栏 `Row` 里），
///   自动测量 items 的固有尺寸并收缩到内容大小。
class GooeyPageView extends StatefulWidget {
  /// 每一页的内容。
  final List<Widget> items;

  /// 圆点直径（逻辑像素）。
  final double ballSize;

  /// 相邻圆点圆心的间距。
  final double spacing;

  /// 高亮球相对普通球的放大倍数。
  final double activeScale;

  /// 高亮球颜色。
  final Color activeColor;

  /// 普通圆点颜色。
  final Color inactiveColor;

  /// 指示器与内容区之间的间距。
  final double indicatorGap;

  /// 自定义的 PageController；不传则内部自建一个。
  final PageController? pageController;

  /// 页面切换完成后的回调。
  final ValueChanged<int>? onPageChanged;

  /// 融球强度，越大圆点之间的液体黏连越明显。
  final double gooeyStrength;

  /// 紧凑模式下页面内容区的固定尺寸；不传则自动按 items 固有尺寸测量。
  final Size? viewportSize;

  const GooeyPageView({
    super.key,
    required this.items,
    this.ballSize = 4,
    this.spacing = 8,
    this.activeScale = 1.6,
    this.activeColor = const Color(0xFF5B8DEF),
    this.inactiveColor = const Color(0xFFC3CFE4),
    this.indicatorGap = 12,
    this.pageController,
    this.onPageChanged,
    this.gooeyStrength = 1,
    this.viewportSize,
  })  : assert(ballSize > 0, 'ballSize 必须大于 0');

  @override
  State<GooeyPageView> createState() => _GooeyPageViewState();
}

class _GooeyPageViewState extends State<GooeyPageView> {
  /// 页面位置代理，仅存一个 double，供 painter 作为 `repaint` 使用。
  ///
  /// 之所以不直接把 PageController 传给 painter：`CustomPainter.toString()`
  /// 会调用 `_repaint.toString()`，而 `ScrollController.toString()` 会读取
  /// `position.pixels`，在首帧布局前会因 `_pixels == null` 而崩溃。
  final ValueNotifier<double> _pageNotifier = ValueNotifier<double>(0);

  late PageController _pageController;
  bool _listening = false;

  /// 紧凑模式测量出的内容尺寸。
  Size? _contentSize;
  final GlobalKey _measureKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    assert(widget.items.isNotEmpty, 'items 不能为空');
    _pageController = widget.pageController ?? PageController();
    _attachListener();
  }

  void _attachListener() {
    if (_listening) return;
    _pageController.addListener(_onPageChanged);
    _listening = true;
  }

  void _detachListener() {
    if (!_listening) return;
    _pageController.removeListener(_onPageChanged);
    _listening = false;
  }

  /// 把 PageController 的滚动位置同步到 [ValueNotifier]。
  void _onPageChanged() {
    if (!_pageController.hasClients) return;
    final pos = _pageController.positions.first;
    // 位置尚未完成首次布局（_pixels 为空）时跳过，避免读空值。
    if (!pos.hasPixels || !pos.hasViewportDimension) return;
    final page = pos.pixels / pos.viewportDimension;
    _pageNotifier.value = page.clamp(0, widget.items.length - 1).toDouble();
  }

  @override
  void didUpdateWidget(covariant GooeyPageView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pageController != oldWidget.pageController) {
      _detachListener();
      if (oldWidget.pageController == null) {
        _pageController.dispose();
      }
      _pageController = widget.pageController ?? PageController();
      _attachListener();
    }
  }

  @override
  void dispose() {
    _detachListener();
    _pageNotifier.dispose();
    if (widget.pageController == null) {
      _pageController.dispose();
    }
    super.dispose();
  }

  /// 在布局完成后读取测量子树的实际尺寸，驱动紧凑模式收缩到内容大小。
  void _scheduleMeasure() {
    if (_contentSize != null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final size = _measureKey.currentContext?.size;
      if (size != null && size.width > 0 && size.height > 0) {
        setState(() => _contentSize = size);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final radius = widget.ballSize / 2;
    // 模糊核必须明显小于圆点半径，否则小圆点模糊后峰值 alpha
    // 会跌到阈值以下直接消失。上限 clamp 到 0.7 * radius 作保护。
    final sigma = (radius * 0.5 * widget.gooeyStrength).clamp(0.5, radius * 0.7);
    // 指示器宽度要留出模糊外溢的空间，避免圆点边缘被裁掉。
    final pad = sigma * 1.5;
    final indicatorWidth =
        widget.ballSize * widget.activeScale + pad * 2;

    return LayoutBuilder(
      builder: (context, constraints) {
        final hasBoundedWidth = constraints.maxWidth.isFinite;
        final hasBoundedHeight = constraints.maxHeight.isFinite;

        if (hasBoundedWidth && hasBoundedHeight) {
          return _buildExpanded(indicatorWidth: indicatorWidth, radius: radius, sigma: sigma, pad: pad);
        }
        return _buildCompact(indicatorWidth: indicatorWidth, radius: radius, sigma: sigma, pad: pad);
      },
    );
  }

  /// 铺满模式：父级宽高有界，PageView 占满，指示器拉伸到等高的左侧一列。
  Widget _buildExpanded({
    required double indicatorWidth,
    required double radius,
    required double sigma,
    required double pad,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: indicatorWidth,
          child: _GooeyIndicator(
            pageNotifier: _pageNotifier,
            count: widget.items.length,
            dotRadius: radius,
            spacing: widget.spacing,
            activeScale: widget.activeScale,
            activeColor: widget.activeColor,
            inactiveColor: widget.inactiveColor,
            sigma: sigma,
            pad: pad,
          ),
        ),
        SizedBox(width: widget.indicatorGap),
        Expanded(
          child: PageView(
            controller: _pageController,
            onPageChanged: widget.onPageChanged,
            children: widget.items,
          ),
        ),
      ],
    );
  }

  /// 紧凑模式：宽高有任一无界（如放进工具栏 Row），给 PageView 一个有界盒子。
  Widget _buildCompact({
    required double indicatorWidth,
    required double radius,
    required double sigma,
    required double pad,
  }) {
    final viewportSize = widget.viewportSize ??
        _contentSize ??
        const Size.square(32);
    _scheduleMeasure();

    return SizedBox(
      width: viewportSize.width + indicatorWidth + widget.indicatorGap,
      height: viewportSize.height,
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          Positioned(
            left: indicatorWidth + widget.indicatorGap,
            top: 0,
            width: viewportSize.width,
            height: viewportSize.height,
            child: PageView(
              controller: _pageController,
              onPageChanged: widget.onPageChanged,
              children: widget.items,
            ),
          ),
          Positioned.fill(
            child: Align(
              alignment: Alignment.centerLeft,
              child: SizedBox(
                width: indicatorWidth,
                child: _GooeyIndicator(
                  pageNotifier: _pageNotifier,
                  count: widget.items.length,
                  dotRadius: radius,
                  spacing: widget.spacing,
                  activeScale: widget.activeScale,
                  activeColor: widget.activeColor,
                  inactiveColor: widget.inactiveColor,
                  sigma: sigma,
                  pad: pad,
                ),
              ),
            ),
          ),
          if (_contentSize == null)
            Positioned(
              left: 0,
              top: 0,
              width: 0,
              height: 0,
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: _ContentMeasureTree(
                    items: widget.items,
                    stackKey: _measureKey,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 不可见的测量子树：放在 0×0 的盒子里，经 [OverflowBox] 放开约束，
/// 让 [Stack] 按 items 的最大固有尺寸撑开，从而量出紧凑模式需要的尺寸。
class _ContentMeasureTree extends StatelessWidget {
  final List<Widget> items;
  final GlobalKey stackKey;

  const _ContentMeasureTree({required this.items, required this.stackKey});

  @override
  Widget build(BuildContext context) {
    return OverflowBox(
      alignment: Alignment.topLeft,
      maxWidth: double.infinity,
      maxHeight: double.infinity,
      child: Stack(
        key: stackKey,
        alignment: Alignment.topLeft,
        clipBehavior: Clip.none,
        children: items,
      ),
    );
  }
}

/// 左侧竖直指示器：先模糊让圆点“渗开”，再用颜色矩阵把 alpha 阈值化，
/// 重叠区域合成为一个带硬边的液态团块。
class _GooeyIndicator extends StatelessWidget {
  final ValueNotifier<double> pageNotifier;
  final int count;
  final double dotRadius;
  final double spacing;
  final double activeScale;
  final Color activeColor;
  final Color inactiveColor;
  final double sigma;
  final double pad;

  const _GooeyIndicator({
    required this.pageNotifier,
    required this.count,
    required this.dotRadius,
    required this.spacing,
    required this.activeScale,
    required this.activeColor,
    required this.inactiveColor,
    required this.sigma,
    required this.pad,
  });

  // alpha 阈值取 0.5（127.5 / 255），高于它的模糊像素被拉满为不透明，
  // 低于它的被清空，从而把模糊的“融合区域”变成硬边液态团块。
  static const List<double> _kGooeyMatrix = [
    1, 0, 0, 0, 0,
    0, 1, 0, 0, 0,
    0, 0, 1, 0, 0,
    0, 0, 0, 8, -1020,
  ];

  @override
  Widget build(BuildContext context) {
    // 顺序：先模糊（ImageFiltered 在内），后阈值（ColorFiltered 在外），
    // 这样模糊出的粘连区域才会被裁剪成硬边。
    return ClipRect(
      child: ColorFiltered(
        colorFilter: const ColorFilter.matrix(_kGooeyMatrix),
        child: ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
          child: CustomPaint(
            painter: _GooeyPainter(
              pageNotifier: pageNotifier,
              count: count,
              dotRadius: dotRadius,
              spacing: spacing,
              activeScale: activeScale,
              activeColor: activeColor,
              inactiveColor: inactiveColor,
              pad: pad,
            ),
          ),
        ),
      ),
    );
  }
}

class _GooeyPainter extends CustomPainter {
  final ValueNotifier<double> pageNotifier;
  final int count;
  final double dotRadius;
  final double spacing;
  final double activeScale;
  final Color activeColor;
  final Color inactiveColor;
  final double pad;

  _GooeyPainter({
    required this.pageNotifier,
    required this.count,
    required this.dotRadius,
    required this.spacing,
    required this.activeScale,
    required this.activeColor,
    required this.inactiveColor,
    required this.pad,
  }) : super(repaint: pageNotifier);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..style = PaintingStyle.fill;
    final cx = size.width / 2;

    // 把圆点序列竖直居中。
    final contentHeight = (count - 1) * spacing;
    final startY = (size.height - contentHeight) / 2;
    double dotY(int i) => startY + i * spacing;

    // 当前页位置（可带小数），高亮球在相邻两个圆点之间插值流动。
    final page = pageNotifier.value;
    final from = page.floor().clamp(0, count - 1);
    final to = math.min(from + 1, count - 1);
    final t = page - from;
    final activeY = lerpDouble(dotY(from), dotY(to), t) ?? dotY(from);

    // 先画所有普通圆点（浅色）。
    paint.color = inactiveColor;
    for (var i = 0; i < count; i++) {
      canvas.drawCircle(Offset(cx, dotY(i)), dotRadius, paint);
    }

    // 再画高亮球（实色、更大），途经的圆点会与之融合成一体。
    paint.color = activeColor;
    canvas.drawCircle(Offset(cx, activeY), dotRadius * activeScale, paint);
  }

  @override
  bool shouldRepaint(covariant _GooeyPainter oldDelegate) {
    return oldDelegate.count != count ||
        oldDelegate.dotRadius != dotRadius ||
        oldDelegate.spacing != spacing ||
        oldDelegate.activeScale != activeScale ||
        oldDelegate.activeColor != activeColor ||
        oldDelegate.inactiveColor != inactiveColor ||
        oldDelegate.pad != pad;
  }
}
