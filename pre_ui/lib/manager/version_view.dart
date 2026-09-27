import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:pre_ui/utils/pcolors.dart';
import 'package:share/version_data.dart';

/// 版本树上的一个节点（含布局位置与分支颜色索引）。
class VersionTreeNode {
  final VersionData data;

  /// 所在分支列（0 起）。
  final int lane;

  /// 分支颜色在调色板中的索引。
  final int colorIndex;

  /// 节点圆心坐标。
  final Offset center;

  /// 是否是分支点（有多个子版本）。
  final bool isBranchPoint;

  const VersionTreeNode({
    required this.data,
    required this.lane,
    required this.colorIndex,
    required this.center,
    required this.isBranchPoint,
  });
}

/// 连接父子版本的一条分支线。
class VersionTreeEdge {
  final Offset from;
  final Offset to;

  /// 线条颜色索引（取子分支的颜色）。
  final int colorIndex;
  final bool sameLane;

  const VersionTreeEdge({
    required this.from,
    required this.to,
    required this.colorIndex,
    required this.sameLane,
  });
}

/// 版本树布局：把版本排成 git 风格的分支列，并计算连线。
class VersionTreeLayout {
  final List<VersionTreeNode> nodes;
  final List<VersionTreeEdge> edges;
  final int laneCount;
  final double width;
  final double height;

  const VersionTreeLayout({
    required this.nodes,
    required this.edges,
    required this.laneCount,
    required this.width,
    required this.height,
  });

  /// 计算布局。版本按时间戳从新到旧从上往下排；
  /// 每个分支占一列，分支点本身保留父分支的颜色，
  /// 分叉出来的新分支取新颜色。
  static VersionTreeLayout compute(
    List<VersionData> versions, {
    double rowHeight = 48,
    double laneWidth = 56,
    double leftPadding = 32,
    double rightPadding = 32,
    double topPadding = 24,
    double bottomPadding = 24,
  }) {
    // 新的在上，时间相同的保持原顺序。
    final indexed = <(VersionData, int)>[
      for (var i = 0; i < versions.length; i++) (versions[i], i),
    ];
    indexed.sort((a, b) {
      final cmp = b.$1.timestamp.compareTo(a.$1.timestamp);
      return cmp != 0 ? cmp : a.$2.compareTo(b.$2);
    });

    final byName = {for (final (v, _) in indexed) v.version: v};
    final childrenOf = <String, List<VersionData>>{};
    for (final (v, _) in indexed) {
      final children = <VersionData>[];
      for (final name in v.childVersion) {
        final child = byName[name];
        if (child != null) {
          children.add(child);
        }
      }
      // 子版本里新的在前，第一个作为主分支延续。
      children.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      childrenOf[v.version] = children;
    }

    final laneOf = <String, int>{};
    final laneColorIndex = <int, int>{};
    final tips = <String?>[];
    var nextColorIndex = 0;

    int newLane() {
      final free = tips.indexOf(null);
      if (free >= 0) {
        laneColorIndex[free] = nextColorIndex++;
        return free;
      }
      final lane = tips.length;
      tips.add(null);
      laneColorIndex[lane] = nextColorIndex++;
      return lane;
    }

    for (final (v, _) in indexed) {
      var lane = tips.indexOf(v.version);
      if (lane < 0) {
        lane = newLane();
      }
      laneOf[v.version] = lane;

      final children = childrenOf[v.version]!;
      // 主分支延续到第一个子版本，其余子版本之后各自开新分支。
      tips[lane] = children.isEmpty ? null : children.first.version;
    }

    final nodes = <VersionTreeNode>[];
    for (var row = 0; row < indexed.length; row++) {
      final (v, _) = indexed[row];
      final lane = laneOf[v.version]!;
      nodes.add(
        VersionTreeNode(
          data: v,
          lane: lane,
          colorIndex: laneColorIndex[lane]!,
          center: Offset(
            leftPadding + lane * laneWidth,
            topPadding + row * rowHeight,
          ),
          isBranchPoint: childrenOf[v.version]!.length > 1,
        ),
      );
    }

    final nodeByVersion = {for (final node in nodes) node.data.version: node};
    final edges = <VersionTreeEdge>[];
    for (final node in nodes) {
      for (final child in childrenOf[node.data.version]!) {
        final childNode = nodeByVersion[child.version];
        if (childNode == null) {
          continue;
        }
        edges.add(
          VersionTreeEdge(
            from: node.center,
            to: childNode.center,
            colorIndex: childNode.colorIndex,
            sameLane: node.lane == childNode.lane,
          ),
        );
      }
    }

    final laneCount = tips.length;
    return VersionTreeLayout(
      nodes: nodes,
      edges: edges,
      laneCount: laneCount,
      width: leftPadding + laneCount * laneWidth + rightPadding,
      height: topPadding + indexed.length * rowHeight + bottomPadding,
    );
  }
}

/// git 风格的版本树小部件。
///
/// 白色背景 + 灰色点阵；分支用不同颜色，悬停节点显示版本信息
/// （淡入淡出），滚轮上下滚动浏览。
class VersionView extends StatefulWidget {
  final List<VersionData> versions;
  final String? selectedVersion;
  final ValueChanged<String>? onSelect;
  final double rowHeight;
  final double laneWidth;

  const VersionView({
    super.key,
    required this.versions,
    this.selectedVersion,
    this.onSelect,
    this.rowHeight = 48,
    this.laneWidth = 56,
  });

  @override
  State<VersionView> createState() => _VersionViewState();
}

class _VersionViewState extends State<VersionView> {
  /// 节点外环与内部实心圆之间的间隙（逻辑像素）。
  static const double _ringGap = 1;

  static const List<Color> _palette = [
    PColors.roseRed,
    PColors.lightOrange,
    PColors.moon,
    PColors.yellowGreen,
    PColors.lightGreen,
    PColors.lightBlue,
    PColors.lavender,
    PColors.brezze,

    PColors.darkTextColor,
  ];

  late VersionTreeLayout _layout;
  VersionTreeNode? _hoveredNode;
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    _layout = VersionTreeLayout.compute(
      widget.versions,
      rowHeight: widget.rowHeight,
      laneWidth: widget.laneWidth,
    );
  }

  @override
  void didUpdateWidget(covariant VersionView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.versions != widget.versions ||
        oldWidget.rowHeight != widget.rowHeight ||
        oldWidget.laneWidth != widget.laneWidth) {
      _layout = VersionTreeLayout.compute(
        widget.versions,
        rowHeight: widget.rowHeight,
        laneWidth: widget.laneWidth,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // 画布至少铺满可视区域,版本少的时候点阵不会只占上面一小块;
          // 版本多、内容高于可视区域时按内容高度滚动。
          final canvasWidth = math.max(
            _layout.width,
            constraints.maxWidth.isFinite ? constraints.maxWidth : 0.0,
          );
          final canvasHeight = math.max(
            _layout.height,
            constraints.maxHeight.isFinite ? constraints.maxHeight : 0.0,
          );
          return SingleChildScrollView(
            child: SizedBox(
              width: canvasWidth,
              height: canvasHeight,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  const Positioned.fill(
                    child: CustomPaint(painter: _DotGridPainter()),
                  ),
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _TreePainter(layout: _layout, palette: _palette),
                    ),
                  ),
                  for (final node in _layout.nodes) _buildNode(node),
                  if (_hoveredNode != null)
                    _buildTooltip(_hoveredNode!, canvasWidth),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildNode(VersionTreeNode node) {
    final color = _palette[node.colorIndex % _palette.length];
    final radius = node.isBranchPoint ? 8.0 : 6.5;
    final isHovered =
        _hovered && _hoveredNode?.data.version == node.data.version;
    final isSelected = widget.selectedVersion == node.data.version;
    final ringWidth = isSelected ? 2.0 : 1.0;
    final ringColor = color;
    return Positioned(
      left: node.center.dx - radius,
      top: node.center.dy - radius,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) {
          setState(() {
            _hoveredNode = node;
            _hovered = true;
          });
        },
        onExit: (_) {
          setState(() {
            _hovered = false;
          });
        },
        child: GestureDetector(
          onTap: () => widget.onSelect?.call(node.data.version),
          // 同心圆:外层描边圆环 + 内层实心圆,中间留出 [_ringGap] 的间隙。
          // 外层底色用白色盖住分支线与阴影,保证间隙干净。
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: radius * 2,
            height: radius * 2,
            // Container 给子节点预留的边距已经包含 border 宽度,
            // 所以这里再留 _ringGap 就是实际的环-圆间隙。
            padding: const EdgeInsets.all(_ringGap),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
              border: Border.all(color: ringColor, width: ringWidth),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: isHovered || isSelected ? 0.35 : 0.18,
                  ),
                  blurRadius: isHovered || isSelected ? 8 : 3,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              decoration: BoxDecoration(shape: BoxShape.circle, color: color),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTooltip(VersionTreeNode node, double canvasWidth) {
    final color = _palette[node.colorIndex % _palette.length];
    const tooltipWidth = 210.0;
    const tooltipHeight = 84.0;
    final maxLeft = canvasWidth - tooltipWidth - 8;
    final left = maxLeft >= 8
        ? (node.center.dx - tooltipWidth / 2).clamp(8.0, maxLeft).toDouble()
        : 8.0;
    var top = node.center.dy - 12 - tooltipHeight;
    if (top < 8) {
      top = node.center.dy + 12;
    }

    return Positioned(
      left: left,
      top: top,
      width: tooltipWidth,
      child: AnimatedOpacity(
        opacity: _hovered ? 1 : 0,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeInOut,
        child: IgnorePointer(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: color, width: 1.5),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black26,
                  blurRadius: 6,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  node.data.version,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: color,
                    fontFamily: 'FiraCode-Regular',
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _formatTimestamp(node.data.timestamp),
                  style: const TextStyle(
                    fontSize: 11,
                    color: Colors.black54,
                    fontFamily: 'FiraCode-Regular',
                  ),
                ),
                if (node.data.description != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    node.data.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _formatTimestamp(DateTime dt) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)} '
        '${two(dt.hour)}:${two(dt.minute)}';
  }
}

/// 白色背景上的灰色点阵。
class _DotGridPainter extends CustomPainter {
  const _DotGridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.grey.withValues(alpha: 0.28)
      ..style = PaintingStyle.fill;
    const spacing = 24.0;
    const radius = 1.6;
    for (var x = spacing; x < size.width; x += spacing) {
      for (var y = spacing; y < size.height; y += spacing) {
        canvas.drawCircle(Offset(x, y), radius, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DotGridPainter oldDelegate) => false;
}

/// 绘制版本树的分支连线。
class _TreePainter extends CustomPainter {
  final VersionTreeLayout layout;
  final List<Color> palette;

  const _TreePainter({required this.layout, required this.palette});

  @override
  void paint(Canvas canvas, Size size) {
    for (final edge in layout.edges) {
      final paint = Paint()
        ..color = palette[edge.colorIndex % palette.length]
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round;
      final path = Path()..moveTo(edge.from.dx, edge.from.dy);
      if (edge.sameLane) {
        path.lineTo(edge.to.dx, edge.to.dy);
      } else {
        final midY = (edge.from.dy + edge.to.dy) / 2;
        path
          ..lineTo(edge.from.dx, midY)
          ..lineTo(edge.to.dx, midY)
          ..lineTo(edge.to.dx, edge.to.dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _TreePainter oldDelegate) {
    return oldDelegate.layout != layout || oldDelegate.palette != palette;
  }
}
