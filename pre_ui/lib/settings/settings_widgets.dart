import 'package:flutter/material.dart';
import 'package:pre_ui/utils/pcolors.dart';

/// 设置页共用的视觉常量。
///
/// 颜色都从现有界面里取：卡片、分割线、危险色和选中色尽量复用，
/// 避免设置页看起来像另一个应用。
abstract final class SettingsStyle {
  static const Color title = PColors.darkTextColor;

  /// 说明文字比原来的 #93A3AA 更深，11px 下也有足够的对比度。
  static const Color hint = Color(0xFF5E737C);

  static const Color sectionTitle = Color(0xFF607D8B);
  static const Color selectedBackground = Color(0xFFD5E3E9);
  static const Color danger = Color(0xFFC0565F);
  static const Color dangerBackground = Color(0xFFFDF3F4);
  static const Color dangerBorder = Color(0xFFF0CDD1);

  /// 设置页整块内容下面的低透明度圆角底板，让页面和背景图之间有一层过渡。
  static const Color surface = Color.fromRGBO(255, 255, 255, 0.42);
  static const Color surfaceBorder = Color.fromRGBO(255, 255, 255, 0.82);

  static const double cardRadius = 12;
}

/// 一个设置分组：小标题 + 卡片。
class SettingsSection extends StatelessWidget {
  const SettingsSection({
    super.key,
    required this.title,
    required this.child,
    this.danger = false,
  });

  final String title;
  final Widget child;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            title,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.2,
              color: danger ? SettingsStyle.danger : SettingsStyle.sectionTitle,
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// 设置卡片：半透明白底、圆角、浅边框，行之间用细分隔线。
class SettingsCard extends StatelessWidget {
  const SettingsCard({super.key, required this.children, this.danger = false});

  final List<Widget> children;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        rows.add(
          Divider(
            height: 1,
            thickness: 1,
            indent: 16,
            endIndent: 16,
            color: PColors.brezze.withValues(alpha: 0.32),
          ),
        );
      }
      rows.add(children[i]);
    }

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: danger
            ? SettingsStyle.dangerBackground
            : Colors.white.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(SettingsStyle.cardRadius),
        border: Border.all(
          color: danger ? SettingsStyle.dangerBorder : Colors.white,
          width: 2,
        ),
        boxShadow: danger
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.07),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Column(children: rows),
    );
  }
}

/// 一行设置：左边标题和说明，右边控件。
///
/// 宽度不足时自动改成上下排布，避免分段按钮把标题挤没。
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.title,
    this.hint,
    required this.trailing,
  });

  final String title;
  final String? hint;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final stacked = constraints.maxWidth < 520;

        final text = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                height: 1.35,
                color: SettingsStyle.title,
              ),
            ),
            if (hint != null) ...[
              const SizedBox(height: 3),
              Text(
                hint!,
                style: const TextStyle(
                  fontSize: 11,
                  height: 1.55,
                  color: SettingsStyle.hint,
                ),
              ),
            ],
          ],
        );

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: stacked
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    text,
                    const SizedBox(height: 12),
                    Align(alignment: Alignment.centerLeft, child: trailing),
                  ],
                )
              : Row(
                  children: [
                    Expanded(child: text),
                    const SizedBox(width: 24),
                    trailing,
                  ],
                ),
        );
      },
    );
  }
}
