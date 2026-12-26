import 'dart:io';

import 'package:pre_server/job_manager.dart';
import 'package:pre_server/protocol.dart';
import 'package:pre_server/server_context.dart';
import 'package:share/share.dart';

/// 后台写任务未结束时拒绝普通写请求，避免它们与任务交错修改版本索引。
///
/// 读请求（列目录、读文件、版本树、统计、下载）不受限制。
void ensureNoActiveJob(ServerContext context) {
  final jobs = context.data['jobs'] as JobManager?;
  if (jobs != null && jobs.hasActive) {
    throw WireException(
      HttpStatus.conflict,
      WireError.jobInProgress,
      'A background job is in progress. Wait for it to finish before retrying.',
    );
  }
}
