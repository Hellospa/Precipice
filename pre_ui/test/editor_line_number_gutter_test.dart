import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pre_ui/utils/editor_line_number_gutter.dart';

const TextStyle _style = TextStyle(fontSize: 10, height: 1.4);
const TextScaler _scaler = TextScaler.noScaling;

List<String> _labels(String text, {double width = 200}) {
  return computeLineNumberLabels(
    text: text,
    textStyle: _style,
    textWidth: width,
    textDirection: TextDirection.ltr,
    textScaler: _scaler,
  );
}

void main() {
  test('每个逻辑行一个行号，空文件也算一行', () {
    expect(_labels('a\nb\nc'), ['1', '2', '3']);
    expect(_labels(''), ['1']);
    expect(_labels('a\n'), ['1', '2']);
    expect(_labels('a\n\nb'), ['1', '2', '3']);
  });

  test('自动换行的后续视觉行留空，不重复行号', () {
    final labels = _labels('abcdef', width: 20);

    expect(labels.length, greaterThan(1));
    expect(labels.first, '1');
    expect(labels.skip(1), everyElement(''));
  });

  test('软换行结束后的逻辑行继续编号', () {
    final labels = _labels('abcdef\nx', width: 20);

    expect(labels.where((label) => label.isNotEmpty), ['1', '2']);
    expect(labels.last, '2');
  });

  test('行号越多 gutter 越宽，且有最小值', () {
    final one = computeLineNumberGutterWidth(
      lineCount: 9,
      numberStyle: _style,
      textScaler: _scaler,
    );
    final thousand = computeLineNumberGutterWidth(
      lineCount: 1000,
      numberStyle: _style,
      textScaler: _scaler,
    );

    expect(one, greaterThanOrEqualTo(28));
    expect(thousand, greaterThan(one));
  });
}
