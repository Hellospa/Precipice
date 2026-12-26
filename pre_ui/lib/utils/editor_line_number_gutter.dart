import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:pre_ui/utils/pcolors.dart';

/// gutter 的左右内边距（行号数字与边框之间的留白）。
const double _gutterPaddingLeft = 6;
const double _gutterPaddingRight = 8;
const double _gutterHorizontalPadding =
    _gutterPaddingLeft + _gutterPaddingRight;

/// 计算编辑器每一「视觉行」左侧要显示的行号。
///
/// 返回值的长度等于排版后的视觉行数：逻辑行的第一行是行号，自动换行产生的
/// 后续行是空串。这样长行折成多行时，行号只出现在逻辑行开头，纵向位置仍与
/// 文本一致。
List<String> computeLineNumberLabels({
  required String text,
  required TextStyle textStyle,
  required double textWidth,
  required TextDirection textDirection,
  required TextScaler textScaler,
}) {
  if (textWidth <= 0) {
    return const ['1'];
  }

  final painter = TextPainter(
    // 空文件也有一行，用空格让排版结果至少产生一个 line metric。
    text: TextSpan(text: text.isEmpty ? ' ' : text, style: textStyle),
    textDirection: textDirection,
    textScaler: textScaler,
  )..layout(maxWidth: textWidth);
  final metrics = painter.computeLineMetrics();
  painter.dispose();

  if (metrics.isEmpty) {
    return const ['1'];
  }

  final labels = <String>[];
  var lineNumber = 1;
  for (var i = 0; i < metrics.length; i++) {
    // hardBreak 表示上一行在逻辑行处结束；软换行后的下一行继续同一个行号。
    if (i == 0 || metrics[i - 1].hardBreak) {
      labels.add('$lineNumber');
      lineNumber++;
    } else {
      labels.add('');
    }
  }
  return labels;
}

/// 根据最大行号的位数计算 gutter 宽度。
double computeLineNumberGutterWidth({
  required int lineCount,
  required TextStyle numberStyle,
  required TextScaler textScaler,
}) {
  final digits = math.max(1, lineCount.toString().length);
  final painter = TextPainter(
    text: TextSpan(text: '9' * digits, style: numberStyle),
    textDirection: TextDirection.ltr,
    textScaler: textScaler,
  )..layout();
  final width = painter.width;
  painter.dispose();
  // 留 2px 余量，避免数字宽度正好等于布局宽度时被舍入误差挤到下一行。
  return (width + _gutterHorizontalPadding + 2).clamp(28.0, 74.0).toDouble();
}

/// 编辑器左侧的行号 gutter。
///
/// 只负责画行号：文本排版由编辑器自己完成，这里用同样的 [textStyle] 和
/// [textWidth] 重新算一遍视觉行，保证自动换行时行号也能对齐。
class EditorLineNumberGutter extends StatefulWidget {
  const EditorLineNumberGutter({
    super.key,
    required this.text,
    required this.textStyle,
    required this.numberStyle,
    required this.textWidth,
    required this.width,
    required this.scrollController,
    required this.textDirection,
    required this.textScaler,
  });

  /// 编辑器里的完整文本。
  final String text;

  /// 编辑器正文样式，用来复现换行位置。
  final TextStyle textStyle;

  /// 行号样式（字号 / 行高与正文一致，颜色更浅）。
  final TextStyle numberStyle;

  /// 正文可用宽度，用来复现编辑器的换行。
  final double textWidth;

  /// gutter 自身的宽度；行号右对齐到其中。
  final double width;

  /// 编辑器内部的滚动控制器，用来让行号跟着正文一起滚动。
  final ScrollController scrollController;

  final TextDirection textDirection;

  final TextScaler textScaler;

  @override
  State<EditorLineNumberGutter> createState() => _EditorLineNumberGutterState();
}

class _EditorLineNumberGutterState extends State<EditorLineNumberGutter> {
  TextPainter? _numbers;

  @override
  void initState() {
    super.initState();
    _layoutNumbers();
  }

  @override
  void didUpdateWidget(covariant EditorLineNumberGutter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text ||
        oldWidget.textStyle != widget.textStyle ||
        oldWidget.numberStyle != widget.numberStyle ||
        oldWidget.textWidth != widget.textWidth ||
        oldWidget.width != widget.width ||
        oldWidget.textDirection != widget.textDirection ||
        oldWidget.textScaler != widget.textScaler) {
      _layoutNumbers();
    }
  }

  @override
  void dispose() {
    _numbers?.dispose();
    super.dispose();
  }

  void _layoutNumbers() {
    _numbers?.dispose();

    final labels = computeLineNumberLabels(
      text: widget.text,
      textStyle: widget.textStyle,
      textWidth: widget.textWidth,
      textDirection: widget.textDirection,
      textScaler: widget.textScaler,
    );
    final numbersWidth = math.max(0.0, widget.width - _gutterHorizontalPadding);
    _numbers = TextPainter(
      text: TextSpan(text: labels.join('\n'), style: widget.numberStyle),
      textDirection: widget.textDirection,
      textScaler: widget.textScaler,
      textAlign: TextAlign.right,
    )..layout(maxWidth: numbersWidth);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFF7FAFB),
        border: Border(
          right: BorderSide(color: PColors.brezze.withValues(alpha: 0.35)),
        ),
      ),
      child: ClipRect(
        child: AnimatedBuilder(
          animation: widget.scrollController,
          builder: (context, _) {
            final numbers = _numbers;
            if (numbers == null) {
              return const SizedBox.expand();
            }
            return CustomPaint(
              painter: _LineNumberPainter(
                numbers: numbers,
                scrollOffset: widget.scrollController.hasClients
                    ? widget.scrollController.offset
                    : 0,
              ),
              child: const SizedBox.expand(),
            );
          },
        ),
      ),
    );
  }
}

class _LineNumberPainter extends CustomPainter {
  const _LineNumberPainter({required this.numbers, required this.scrollOffset});

  final TextPainter numbers;
  final double scrollOffset;

  @override
  void paint(Canvas canvas, Size size) {
    numbers.paint(canvas, Offset(_gutterPaddingLeft, -scrollOffset));
  }

  @override
  bool shouldRepaint(covariant _LineNumberPainter oldDelegate) {
    return oldDelegate.numbers != numbers ||
        oldDelegate.scrollOffset != scrollOffset;
  }
}
