import 'dart:math';

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 全窗口背景。
///
/// 从 manager_background.png 中随机截取一块与设备显示大小同比例的区域,
/// 等比覆盖整个窗口。每次 [init] 都会随机一个新的展示起始点,
/// 并且保证起始点之后图片的剩余区域不小于设备显示大小,背景不会露出空白。
class ManagerBackground extends StatelessWidget {
  const ManagerBackground({super.key});

  static final Random _random = Random();

  static ui.Image? _image;
  static Size? _imageSize;
  static Size _displaySize = Size.zero;
  static Offset _start = Offset.zero;

  /// 加载背景图,并随机选择一个展示起始点。
  static Future<void> init() async {
    final data = await rootBundle.load(
      'assets/images/manager/manager_background.png',
    );
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    final frame = await codec.getNextFrame();
    _image = frame.image;
    _imageSize = Size(
      frame.image.width.toDouble(),
      frame.image.height.toDouble(),
    );
    _displaySize = _deviceDisplaySize();
    _start = _randomStart(_displaySize);
  }

  static Size _deviceDisplaySize() {
    final view = WidgetsBinding.instance.platformDispatcher.implicitView;
    if (view == null) {
      return Size.zero;
    }
    return view.physicalSize / view.devicePixelRatio;
  }

  static Offset _randomStart(Size displaySize) {
    if (displaySize.isEmpty) {
      return Offset.zero;
    }
    final imageSize = _imageSize!;
    final viewSize = _coverViewSize(displaySize, imageSize);
    // 起始点之后必须还能放下整个取景区(即剩余不小于显示大小)。
    final maxX = max(0.0, imageSize.width - viewSize.width);
    final maxY = max(0.0, imageSize.height - viewSize.height);
    return Offset(
      _random.nextDouble() * maxX,
      _random.nextDouble() * maxY,
    );
  }

  static Size _coverViewSize(Size size, Size imageSize) {
    // BoxFit.cover 语义:图片内与显示区域同比例的最大取景窗口。
    final scale = max(
      size.width / imageSize.width,
      size.height / imageSize.height,
    );
    return Size(size.width / scale, size.height / scale);
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    final imageSize = _imageSize;
    if (image == null || imageSize == null) {
      return const SizedBox.shrink();
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        if (size.isEmpty) {
          return const SizedBox.shrink();
        }
        final viewSize = _coverViewSize(size, imageSize);
        // 实际窗口与 init 时记录的显示大小可能不同,clamp 保证不越出图片。
        final maxX = max(0.0, imageSize.width - viewSize.width);
        final maxY = max(0.0, imageSize.height - viewSize.height);
        final startX = min(_start.dx, maxX);
        final startY = min(_start.dy, maxY);
        return CustomPaint(
          size: size,
          painter: _BackgroundPainter(
            image,
            Rect.fromLTWH(startX, startY, viewSize.width, viewSize.height),
          ),
        );
      },
    );
  }
}

class _BackgroundPainter extends CustomPainter {
  final ui.Image _image;
  final Rect _srcRect;

  _BackgroundPainter(this._image, this._srcRect);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawImageRect(
      _image,
      _srcRect,
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.high,
    );
  }

  @override
  bool shouldRepaint(covariant _BackgroundPainter oldDelegate) {
    return oldDelegate._image != _image || oldDelegate._srcRect != _srcRect;
  }
}
