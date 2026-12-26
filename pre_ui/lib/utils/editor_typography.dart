import 'package:flutter/material.dart';
import 'package:pre_ui/core/settings/app_settings.dart';
import 'package:pre_ui/utils/pcolors.dart';

/// 编辑器正文的统一样式。
///
/// 设置页的预览和右侧实际编辑器都走这里，避免两边字号/行高各写一份后走样。
TextStyle editorTextStyle() {
  final settings = AppSettings.instance;
  return TextStyle(
    fontFamily: 'FiraCode-Regular',
    fontSize: settings.editorFontSize.toDouble(),
    fontWeight: settings.editorFontWeight,
    height: settings.editorLineHeight,
    color: PColors.darkTextColor,
  );
}

/// 行号 gutter 的样式。
///
/// 字号 / 行高必须和正文一致，否则行号会和文本行错位；颜色比正文浅，
/// 字重固定常规，不跟随正文的粗体设置。
TextStyle editorLineNumberStyle() {
  final settings = AppSettings.instance;
  return TextStyle(
    fontFamily: 'FiraCode-Regular',
    fontSize: settings.editorFontSize.toDouble(),
    fontWeight: FontWeight.w400,
    height: settings.editorLineHeight,
    color: const Color(0xFF93A3AA),
  );
}
