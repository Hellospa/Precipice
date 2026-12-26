import 'package:flutter_test/flutter_test.dart';
import 'package:pre_ui/core/models/overview_stats.dart';
import 'package:share/share.dart';

void main() {
  test('initialized 跟着服务端返回，缺字段时按已初始化处理', () {
    expect(OverviewStats.fromJson({}).initialized, isTrue);
    expect(
      OverviewStats.fromJson({WireKey.initialized: false}).initialized,
      isFalse,
    );
    expect(
      OverviewStats.fromJson({WireKey.initialized: true}).initialized,
      isTrue,
    );
  });
}
