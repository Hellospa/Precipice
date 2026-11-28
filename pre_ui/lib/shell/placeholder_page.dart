import 'package:flutter/material.dart';
import 'package:pre_ui/utils/pcolors.dart';

/// 内容页的占位卡片：图标 + 标题 + 说明。
///
/// 仪表盘、设置这些页面先占位，后续把真实内容替换进来即可。
class PlaceholderPage extends StatelessWidget {
  const PlaceholderPage({
    super.key,
    required this.iconPath,
    required this.title,
    required this.message,
  });

  final String iconPath;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.82),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white, width: 2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 12,
              children: [
                Image.asset(
                  iconPath,
                  width: 48,
                  height: 48,
                  color: PColors.darkTextColor,
                ),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: PColors.darkTextColor,
                  ),
                ),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    height: 1.5,
                    color: Color(0xFF6F858F),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
