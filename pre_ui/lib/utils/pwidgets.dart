import 'package:flutter/material.dart';
import 'package:pre_ui/utils/pcolors.dart';

/// 规范化按钮样式
class PrecipiceIconButton extends StatefulWidget {
  final Widget child;
  final VoidCallback? onPressed;
  final double width;
  final double height;

  const PrecipiceIconButton({
    super.key,
    required this.child,
    this.onPressed,
    this.height = 40,
    this.width = 40,
  });

  @override
  _PrecipiceIconButtonState createState() => _PrecipiceIconButtonState();
}

class _PrecipiceIconButtonState extends State<PrecipiceIconButton>
    with SingleTickerProviderStateMixin {
  bool isHovered = false;
  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 180),
      vsync: this,
    );

    _scaleAnimation = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(
          begin: 1.0,
          end: 1.15,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 1,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: 1.15,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.easeIn)),
        weight: 1,
      ),
    ]).animate(_controller);
  }

  @override
  void dispose() {
    super.dispose();
    _controller.dispose();
  }

  void _onHover(bool hover) {
    if (!mounted) return;
    setState(() {
      isHovered = hover;
      if (hover) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final backgroundColor = isHovered
        ? theme.colorScheme.primary.withValues(alpha: 0.12)
        : Colors.transparent;

    return MouseRegion(
      onEnter: (_) => _onHover(true),
      onExit: (_) => _onHover(false),
      cursor: widget.onPressed != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedBuilder(
          animation: _scaleAnimation,
          builder: (context, child) {
            return Transform.scale(scale: _scaleAnimation.value, child: child);
          },
          child: AnimatedContainer(
            width: widget.width,
            height: widget.height,
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: backgroundColor,
              borderRadius: BorderRadius.circular(12),
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

class CircleLoadingButton extends StatefulWidget {
  final Future<void> Function() onPressed;
  final Widget? child;
  final bool enableFaild;

  const CircleLoadingButton({
    super.key,
    required this.onPressed,
    required this.enableFaild,
    this.child,
  });

  @override
  State<CircleLoadingButton> createState() => _CicleLoadingButtonState();
}

class _CicleLoadingButtonState extends State<CircleLoadingButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;

  bool isLoading = false;
  bool isDone = false;
  bool isFailed = false;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      duration: const Duration(milliseconds: 180),
      vsync: this,
    );

    _scaleAnimation = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(
          begin: 1.0,
          end: 1.15,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 1,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: 1.15,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.easeIn)),
        weight: 1,
      ),
    ]).animate(_controller);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _child() {
    if (isLoading) {
      return Image.asset(
        "assets/images/share/loading-circle.gif",
        key: const ValueKey("loading"),
      );
    }

    if (isDone) {
      return Image.asset(
        "assets/images/share/done.png",
        key: const ValueKey("done"),
        color: const Color.fromARGB(255, 104, 184, 107),
      );
    }

    if (widget.enableFaild && isFailed) {
      return Image.asset(
        "assets/images/share/failed.png",
        key: const ValueKey("failed"),
        color: const Color.fromARGB(255, 255, 104, 104),
      );
    }

    return KeyedSubtree(
      key: const ValueKey("normal"),
      child: widget.child ?? const SizedBox.shrink(),
    );
  }

  Future<void> _pop() async {
    _controller.reset();
    await _controller.forward();
  }

  Future<void> _handlePressed() async {
    if (isLoading || isDone) return;

    setState(() {
      isLoading = true;
    });

    try {
      await widget.onPressed();
    } catch (e) {
      setState(() {
        isLoading = false;
        isFailed = true;
      });

      await _pop();

      await Future.delayed(const Duration(seconds: 1));

      if (!mounted) return;

      setState(() {
        isFailed = false;
      });
      isFailed = true;
    } finally {
      if (!mounted || isFailed) {
        isFailed = false;
        return;
      }

      setState(() {
        isLoading = false;
        isDone = true;
      });

      await _pop();

      await Future.delayed(const Duration(seconds: 1));

      if (!mounted) return;

      setState(() {
        isDone = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _scaleAnimation,
      builder: (context, child) {
        return PrecipiceIconButton(
          onPressed: _handlePressed,
          child: ScaleTransition(
            scale: _scaleAnimation,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 150),
              switchInCurve: Curves.easeOut,
              switchOutCurve: Curves.easeIn,
              transitionBuilder: (child, animation) {
                return FadeTransition(opacity: animation, child: child);
              },
              child: _child(),
            ),
          ),
        );
      },
    );
  }
}

/// `rquired`: IntrinsicHeight 或其他框定大小的父组件
class VerticalSpiltLine extends StatelessWidget {
  final double width;
  final Color? color;
  final Gradient? gradient;

  const VerticalSpiltLine({
    super.key,
    required this.width,
    this.color,
    this.gradient,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      decoration: BoxDecoration(gradient: gradient, color: color),
    );
  }

  Widget gradientVertical() {
    return Container(
      width: width,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.transparent,
            PColors.brezze,
            PColors.brezze,
            Colors.transparent,
          ],
          stops: [0.0, 0.25, 0.75, 1.0],
        ),
      ),
    );
  }
}

/// `rquired`: IntrinsicWidth 或其他框定大小的父组件
class HorizontalSpiltLine extends StatelessWidget {
  final double height;
  final Color? color;
  final Gradient? gradient;

  const HorizontalSpiltLine({
    super.key,
    required this.height,
    this.color,
    this.gradient,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: BoxDecoration(gradient: gradient, color: color),
    );
  }

  Widget gradientHorizontal() {
    return Container(
      height: height,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Colors.transparent,
            PColors.brezze,
            PColors.brezze,
            Colors.transparent,
          ],
          stops: [0.0, 0.25, 0.75, 1.0],
        ),
      ),
    );
  }
}

/// 统一的轻提示样式：与工具栏、侧边栏一致的白底圆角 + 加粗蓝灰小字。
///
/// 新加的提示都走这里，避免 `Tooltip` 落回 Material 默认的深色样式。
class PrecipiceTooltip extends StatelessWidget {
  const PrecipiceTooltip({
    super.key,
    required this.message,
    required this.child,
    this.waitDuration = const Duration(milliseconds: 400),
    this.preferBelow = true,
    this.verticalOffset = 10,
  });

  final String message;
  final Widget child;
  final Duration waitDuration;
  final bool preferBelow;
  final double verticalOffset;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: message,
      waitDuration: waitDuration,
      preferBelow: preferBelow,
      verticalOffset: verticalOffset,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        color: Colors.white70,
      ),
      textStyle: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: Color.fromARGB(197, 96, 125, 139),
      ),
      child: child,
    );
  }
}
