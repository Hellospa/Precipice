import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/job_manager.dart';
import 'package:pre_server/protocol.dart';
import 'package:pre_server/server_context.dart';
import 'package:share/share.dart';

/// `POST /api/jobs` —— 后台任务状态。
///
/// - `{"command":"get","jobId":12}` → `{job}`；任务不存在返回 404。
/// - `{"command":"list","limit":20}` → `{jobs:[...]}`，按 id 倒序。
///
/// 长操作接口返回的 `data.job` 可以直接拿来查询；任务结束后
/// `job.status` 为 `succeeded` 或 `failed`，结果在 `job.result`。
Future<Response> onRequest(RequestContext context) =>
    handleWire(() => _handle(context));

Future<Response> _handle(RequestContext context) async {
  final request = await WireRequest.read(context);
  final serverContext = context.read<ServerContext>();
  final jobs = serverContext.data['jobs'] as JobManager?;
  if (jobs == null) {
    throw WireException(
      HttpStatus.internalServerError,
      WireError.notConfigured,
      'The background job queue is not available.',
    );
  }

  switch (request.command) {
    case WireCommand.jobGet:
      final raw = request.body[WireKey.jobId];
      final id = raw is int ? raw : (raw is String ? int.tryParse(raw) : null);
      if (id == null) {
        throw WireException.invalidArgument(
          'Missing or invalid "${WireKey.jobId}".',
        );
      }
      final job = jobs.getJob(id);
      if (job == null) {
        throw WireException.notFound('Job not found: $id');
      }
      return wireOk({WireKey.job: job.toJson()});
    case WireCommand.jobList:
      final rawLimit = request.body[WireKey.limit];
      final limit = rawLimit is int ? rawLimit : 50;
      return wireOk({
        WireKey.jobs: [
          for (final job in jobs.recent(limit: limit)) job.toJson(),
        ],
      });
    default:
      throw WireException.invalidCommand('Unknown command: ${request.command}');
  }
}
