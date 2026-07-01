import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter/material.dart';

class RefreshButton extends StatefulWidget {
  /// 一些很耗时的任务
  final Future<void> Function() onPressed;

  RefreshButton({required this.onPressed});

  @override
  _RefreshButtonState createState() => _RefreshButtonState();
}

class _RefreshButtonState extends State<RefreshButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> rotationAnimation;
  bool isRefreshing = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: Duration(seconds: 2),
      vsync: this,
    );
    rotationAnimation = TweenSequence<double>([
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: 0, end: 360),
        weight: 1,
      ),
      TweenSequenceItem<double>(tween: ConstantTween(360), weight: 1),
    ]).animate(_controller);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return IconButton(
          icon: SvgPicture.asset('assets/images/manager/refresh.svg'),
          onPressed: () async {
            if (isRefreshing) return;

            _controller.repeat();
            try {
              isRefreshing = true;
              await widget.onPressed();
            } finally {
              _controller.stop();
              _controller.reset();
              isRefreshing = false;
            }
          },
        );
      },
    );
  }
}
