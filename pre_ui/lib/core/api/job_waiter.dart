import 'package:share/share.dart';

import 'api_client.dart';
import 'api_exception.dart';

/// 轮询后台任务直到终态，成功时返回 `job.result`。
///
/// 长操作接口现在只返回 202 + `{job}`；原本直接拿最终结果的仓库方法在内部调用
/// 这里，所以页面层仍然只需 `await copyFrom()/publishBuffer()`。网络抖动时
/// 对只读的任务查询做有限次重试，不会重复提交写命令。
Future<Map<String, dynamic>> waitForJobResult(
  ApiClient client,
  Map<String, dynamic> initialJob, {
  Duration pollInterval = const Duration(milliseconds: 300),
}) async {
  var job = initialJob;
  var networkFailures = 0;

  while (true) {
    final status = job[WireKey.status] as String? ?? '';
    if (status == WireJobStatus.succeeded) {
      final result = job[WireKey.result];
      return result is Map
          ? Map<String, dynamic>.from(result)
          : <String, dynamic>{};
    }
    if (status == WireJobStatus.failed) {
      throw ApiException.wire(
        statusCode: 500,
        code: job[WireKey.errorCode] as String?,
        message: job[WireKey.errorMessage] as String?,
      );
    }

    final id = job[WireKey.id];
    if (id is! int) {
      throw StateError('The server returned a job without a numeric id.');
    }
    if (pollInterval > Duration.zero) {
      await Future<void>.delayed(pollInterval);
    }

    try {
      final response = await client.post(WireEndpoint.jobs, {
        WireKey.command: WireCommand.jobGet,
        WireKey.jobId: id,
      }, authorize: true);
      final data = response.unwrapEnvelope() as Map<String, dynamic>;
      final next = data[WireKey.job];
      if (next is! Map) {
        throw StateError('The server returned a malformed job.');
      }
      job = Map<String, dynamic>.from(next);
      networkFailures = 0;
    } on ApiException catch (error) {
      // 写命令已经由服务端接受；任务查询是只读的，短暂断网后可以继续问，
      // 不应该把仍在后台跑的任务误报成失败。
      if (error.isNetwork && networkFailures < 6) {
        networkFailures++;
        await Future<void>.delayed(
          Duration(milliseconds: 300 * networkFailures),
        );
        continue;
      }
      rethrow;
    }
  }
}
