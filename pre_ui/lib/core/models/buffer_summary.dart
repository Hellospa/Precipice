import 'package:share/share.dart';

/// `/api/buffer list` 返回的一条缓冲区摘要（不含任务明细）。
class BufferSummary {
  const BufferSummary({
    required this.version,
    required this.pending,
    required this.updatedAt,
    required this.name,
  });

  /// 版本 ID。
  final String version;

  /// 版本显示名（旧服务端可能没有该字段，回退为 ID）。
  final String name;
  final int pending;
  final DateTime? updatedAt;

  factory BufferSummary.fromJson(Map<String, dynamic> json) {
    return BufferSummary(
      version: json[WireKey.version] as String? ?? '',
      name:
          json[WireKey.name] as String? ??
          json[WireKey.version] as String? ??
          '',
      pending: (json[WireKey.pending] as num?)?.toInt() ?? 0,
      updatedAt: DateTime.tryParse(json[WireKey.updatedAt] as String? ?? ''),
    );
  }
}
