import 'package:share/share.dart';

/// `/api/version diff` 的 `counts`。
class DiffCounts {
  const DiffCounts({
    required this.add,
    required this.modify,
    required this.delete,
    required this.unchanged,
    required this.ignored,
    required this.kept,
  });

  final int add;
  final int modify;
  final int delete;
  final int unchanged;
  final int ignored;
  final int kept;

  /// 需要动手的变更数（新增 + 修改 + 删除）。
  int get changed => add + modify + delete;

  factory DiffCounts.fromJson(Map<String, dynamic> json) {
    int value(String key) => (json[key] as num?)?.toInt() ?? 0;
    return DiffCounts(
      add: value(WireKey.countAdd),
      modify: value(WireKey.countModify),
      delete: value(WireKey.countDelete),
      unchanged: value(WireKey.unchanged),
      ignored: value(WireKey.ignored),
      kept: value(WireKey.kept),
    );
  }
}
