import 'package:share/share.dart';

/// 缓冲区里的一条待发布改动（服务端 `/api/buffer list` 返回的一项）。
class BufferTask {
  /// 构造一条待发布改动。
  const BufferTask({
    required this.path,
    required this.operation,
    this.name,
    this.syncMode,
  });

  /// 版本内的虚拟路径。
  final String path;

  /// 操作名：`add` / `modify` / `delete` / `rename` / `changeSyncMode`。
  ///
  /// 服务端直接复用 `FileTaskType` 的名字，未知取值原样保留、由界面兜底展示。
  final String operation;

  /// 重命名后的新名字（仅 `rename` 有）。
  final String? name;

  /// 目标同步模式（仅 `changeSyncMode` 有）。
  final SyncMode? syncMode;

  /// 从 `{"path": ..., "operation": ..., "name"?, "syncMode"?}` 解析。
  factory BufferTask.fromJson(Map<String, dynamic> json) {
    final modeName = json[WireKey.syncMode] as String?;
    return BufferTask(
      path: json[WireKey.path] as String? ?? '',
      operation: json[WireKey.operation] as String? ?? '',
      name: json[WireKey.name] as String?,
      syncMode: SyncMode.values.asNameMap()[modeName],
    );
  }
}
