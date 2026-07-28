import 'package:flutter/material.dart';

class GridPainter extends CustomPainter {
  final double strokeWidth;
  final double radius;
  late Shader shader;
  final Animation<double> animation;

  GridPainter({
    required this.animation,
    this.strokeWidth = 1.0,
    this.radius = 40.0,
  }) : super(repaint: animation) {
    shader = const LinearGradient(
      colors: [
        Color.fromARGB(255, 122, 183, 153),
        Color.fromARGB(255, 214, 123, 91),
      ],
      stops: [0.4, 1.0],
    ).createShader(Rect.fromLTWH(0, 0, 800, 800));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..shader = shader
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;

    final path = Path();
    final double offset = ((animation.value * radius * 2) % (radius * 2))
        .floorToDouble();
    for (double x = offset; x < size.width + radius * 2; x += radius * 2) {
      path.moveTo(x, 0);
      path.lineTo(x, size.height);
    }
    for (double y = offset; y < size.height + radius * 2; y += radius * 2) {
      path.moveTo(0, y);
      path.lineTo(size.width, y);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant GridPainter oldDelegate) => false;
}

class MoveGrid extends StatefulWidget {
  const MoveGrid({super.key});

  @override
  _MoveGridState createState() => _MoveGridState();
}

class _MoveGridState extends State<MoveGrid>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: Duration(seconds: 4),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(
      child: RepaintBoundary(
        child: CustomPaint(painter: GridPainter(animation: _controller)),
      ),
    );
  }
}
