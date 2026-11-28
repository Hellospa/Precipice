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
    height: settings.editorLineHeight,
    color: PColors.darkTextColor,
  );
}
