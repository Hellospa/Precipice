import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/manager/tile_context_menu.dart';
import 'package:pre_ui/utils/pcolors.dart';
import 'package:share/share.dart';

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

  /// 换列时的横向偏移在竖直方向占用的高度（带符号，方向与父节点到子节点
  /// 一致，也就是子节点在上时为负）。
  ///
  /// 同列连线用不到，固定为 0。线从父节点竖直出发，用这段高度平滑地
  /// 挪到子节点所在列，再竖直连到子节点。
  final double bend;

  const VersionTreeEdge({
    required this.from,
    required this.to,
    required this.colorIndex,
    required this.sameLane,
    this.bend = 0,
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
  /// 主分支沿着最新子版本所在的列走，只有真正分叉出来的新分支才另开一列。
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
    final parentOf = <String, String>{};
    for (final (v, _) in indexed) {
      final children = <VersionData>[];
      for (final name in v.childVersions) {
        final child = byName[name];
        if (child != null) {
          children.add(child);
        }
      }
      // 子版本里新的在前，第一个作为主分支延续。
      children.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      childrenOf[v.version] = children;
      for (final child in children) {
        // 同一个版本被多个父列出来时，以先声明的那条为准。
        parentOf.putIfAbsent(child.version, () => v.version);
      }
    }

    final laneOf = <String, int>{};
    final laneColorIndex = <int, int>{};
    // 每一列下一行要连到的版本：从上往下扫时，用它判断版本该落进哪一列。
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
      final children = childrenOf[v.version]!;
      // 主分支沿最新子版本所在的列往下走；其余子版本所在的列到这一行
      // 就结束（它们的连线在分支点上方以曲线并进主分支）。
      final mainChildLane = children.isEmpty
          ? -1
          : laneOf[children.first.version] ?? -1;
      var lane = mainChildLane >= 0 && tips[mainChildLane] == v.version
          ? mainChildLane
          : tips.indexOf(v.version);
      if (lane < 0) {
        lane = newLane();
      } else {
        for (var i = 0; i < tips.length; i++) {
          if (i != lane && tips[i] == v.version) {
            tips[i] = null;
          }
        }
      }
      laneOf[v.version] = lane;
      tips[lane] = parentOf[v.version];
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
        final sameLane = node.lane == childNode.lane;
        // 跨列线只在父节点上方那一格里横移：曲线太长了会斜着穿过别的
        // 分支，所以横移高度最多占一行的 0.8，也不超过父子之间的行距。
        final dy = childNode.center.dy - node.center.dy;
        final bend = sameLane || dy == 0
            ? 0.0
            : dy.sign * math.min(rowHeight * 0.8, dy.abs());
        edges.add(
          VersionTreeEdge(
            from: node.center,
            to: childNode.center,
            colorIndex: childNode.colorIndex,
            sameLane: sameLane,
            bend: bend,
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

/// 版本树里的子树：从 [version] 开始，连同它派生出来的所有版本。
///
/// [version] 不在 [versions] 里时返回空列表；`childVersions` 指向不存在
/// 版本的项会被忽略，循环引用由去重挡住。
List<String> collectVersionSubtree(List<VersionData> versions, String version) {
  final byName = {for (final node in versions) node.version: node};
  if (!byName.containsKey(version)) {
    return const [];
  }
  final result = <String>[];
  void visit(String name) {
    final node = byName[name];
    if (node == null || result.contains(name)) {
      return;
    }
    result.add(name);
    for (final child in node.childVersions) {
      visit(child);
    }
  }

  visit(version);
  return result;
}

/// git 风格的版本树小部件。
///
/// 白色背景 + 灰色点阵；分支用不同颜色，悬停节点显示版本信息
/// （淡入淡出），滚轮上下滚动浏览。
///
/// [currentVersion] 是服务端当前正在运行的版本，对应节点旁边会带一枚
/// “运行中”标签；它和 [selectedVersion]（用户选中的版本）是两件事，
/// 二者可以同时出现在同一个节点上。
class VersionView extends StatefulWidget {
  final List<VersionData> versions;
  final String? selectedVersion;
  final String? currentVersion;
  final ValueChanged<String>? onSelect;

  /// 右键菜单：把该版本设为服务端的运行版本。
  final ValueChanged<String>? onSetRunning;

  /// 右键菜单：删除该版本以及从它派生出来的所有版本。
  final ValueChanged<String>? onDeleteVersion;

  /// 右键菜单：只改显示名，版本 ID 不变。
  final ValueChanged<String>? onRenameVersion;

  final double rowHeight;
  final double laneWidth;

  const VersionView({
    super.key,
    required this.versions,
    this.selectedVersion,
    this.currentVersion,
    this.onSelect,
    this.onSetRunning,
    this.onDeleteVersion,
    this.onRenameVersion,
    this.rowHeight = 48,
    this.laneWidth = 56,
  });

  @override
  State<VersionView> createState() => _VersionViewState();
}

class _VersionViewState extends State<VersionView> {
  /// 节点外环与内部实心圆之间的间隙（逻辑像素）。
  static const double _ringGap = 1;

  /// 节点的可点击 / 可悬停范围：比圆点大一圈，右键点小圆点才好瞄。
  /// 行距 48、列距 56，放大到 26 不会压到相邻节点。
  static const double _hitSize = 26;

  /// “运行中”标签的配色：刻意不用 [_palette] 里的分支色，
  /// 免得和某个分支长得一样、分不清哪是标记。
  static const Color _runningColor = Color(0xFF3E8E62);
  static const Color _runningBackground = Color(0xFFE7F4EC);

  /// 标签高度（字号 10 + 上下内边距 2*2 + 描边 2），用于垂直居中。
  static const double _runningBadgeHeight = 17;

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
                  for (final node in _layout.nodes)
                    if (_isRunning(node)) _buildRunningBadge(node),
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
    final radius = _radiusOf(node);
    final isHovered =
        _hovered && _hoveredNode?.data.version == node.data.version;
    final isSelected = widget.selectedVersion == node.data.version;
    final ringWidth = isSelected ? 2.0 : 1.0;
    final ringColor = color;
    return Positioned(
      // 命中区域比圆点大一圈：右键点小圆点很难瞄。
      left: node.center.dx - _hitSize / 2,
      top: node.center.dy - _hitSize / 2,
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
          behavior: HitTestBehavior.opaque,
          onTap: () => widget.onSelect?.call(node.data.version),
          // 右键：设为运行版本 / 删除这棵子树（菜单项由调用方处理确认弹窗）。
          onSecondaryTapDown: (details) {
            _showNodeMenu(node, details.globalPosition);
          },
          child: SizedBox(
            width: _hitSize,
            height: _hitSize,
            child: Center(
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
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 节点半径：分支点略大，普通节点小一点。
  static double _radiusOf(VersionTreeNode node) =>
      node.isBranchPoint ? 8.0 : 6.5;

  /// 右键菜单：版本名作标题，操作项按“是否已经在运行”挑。
  ///
  /// 删除项在“会把整个版本树删空”时不出现——服务端同样会拒绝这种请求，
  /// 这里先挡一道，免得用户确认完才收到一条错误。
  Future<void> _showNodeMenu(
    VersionTreeNode node,
    Offset globalPosition,
  ) async {
    if (widget.onSetRunning == null &&
        widget.onDeleteVersion == null &&
        widget.onRenameVersion == null) {
      return;
    }
    final l10n = AppLocalizations.of(context);
    final version = node.data.version;
    final displayName = node.data.name;
    final isRunning = widget.currentVersion == version;
    final subtree = collectVersionSubtree(widget.versions, version);
    final canDelete =
        widget.onDeleteVersion != null &&
        subtree.isNotEmpty &&
        subtree.length < widget.versions.length;

    final actions = <TileMenuItem>[
      if (widget.onSetRunning != null && !isRunning)
        TileMenuItem.action(
          l10n.versionMenuSetRunning,
          leading: _menuIcon(Icons.play_arrow_rounded, color: _runningColor),
          onSelected: () => widget.onSetRunning!(version),
        ),
      if (widget.onRenameVersion != null)
        TileMenuItem.action(
          l10n.versionMenuRename,
          leading: _menuIcon(Icons.edit_outlined, color: PColors.darkTextColor),
          onSelected: () => widget.onRenameVersion!(version),
        ),
      if (canDelete)
        TileMenuItem.action(
          l10n.versionMenuDelete,
          leading: _menuIcon(
            Icons.delete_outline_rounded,
            color: PColors.roseRed,
          ),
          onSelected: () => widget.onDeleteVersion!(version),
        ),
    ];
    if (actions.isEmpty) {
      return;
    }

    await showTileContextMenu(context, globalPosition, [
      TileMenuItem.header(displayName),
      for (var i = 0; i < actions.length; i++) ...[
        // 危险操作和普通操作之间留一条分割线。
        if (i > 0) const TileMenuItem.divider(),
        actions[i],
      ],
    ]);
  }

  Widget _menuIcon(IconData icon, {Color color = PColors.darkTextColor}) {
    return Icon(icon, size: 16, color: color);
  }

  /// 该节点是不是服务端正在运行的版本。
  bool _isRunning(VersionTreeNode node) {
    final current = widget.currentVersion;
    return current != null &&
        current.isNotEmpty &&
        current == node.data.version;
  }

  /// 真正“跑着”的那个版本，在节点右侧挂一枚标签。
  ///
  /// 每行只有一个节点，所以标签只会盖在相邻分支的竖线上，不会压到别的节点。
  Widget _buildRunningBadge(VersionTreeNode node) {
    return Positioned(
      left: node.center.dx + _radiusOf(node) + 5,
      top: node.center.dy - _runningBadgeHeight / 2,
      child: IgnorePointer(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
          decoration: BoxDecoration(
            color: _runningBackground,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: _runningColor, width: 1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.12),
                blurRadius: 3,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: Text(
            AppLocalizations.of(context).versionRunning,
            style: const TextStyle(
              fontSize: 10,
              height: 1.1,
              fontWeight: FontWeight.w600,
              color: _runningColor,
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
                  node.data.name,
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
                if (node.data.description.isNotEmpty) ...[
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
      if (edge.sameLane || edge.bend == 0) {
        path.lineTo(edge.to.dx, edge.to.dy);
      } else {
        // 换列时走 S 形：先竖直离开父节点，再用三次贝塞尔横移过去，最后
        // 竖直连到子节点。两个控制点都放在半程高度上，首尾切线竖直，
        // 和两端直线接起来没有折角。
        final curveEndY = edge.from.dy + edge.bend;
        final controlY = edge.from.dy + edge.bend / 2;
        path
          ..cubicTo(
            edge.from.dx,
            controlY,
            edge.to.dx,
            controlY,
            edge.to.dx,
            curveEndY,
          )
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
