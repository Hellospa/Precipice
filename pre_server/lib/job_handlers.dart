import 'package:pre_server/buffer_store.dart';
import 'package:pre_server/file_update.dart';
import 'package:pre_server/job_manager.dart';
import 'package:pre_server/job_store.dart';
import 'package:pre_server/server_context.dart';
import 'package:pre_server/sync.dart';
import 'package:pre_server/version_indexer.dart';
import 'package:share/share.dart';

/// 把三个长操作注册到后台执行器。任务只接收小 JSON payload（版本名等），
/// 真正的文件流 / 索引变更都在 worker 里完成，HTTP 请求不再一直挂着。
void registerDefaultJobHandlers(JobManager jobs, ServerContext context) {
  jobs
    ..register(WireJobType.copyFrom, (job, progress) {
      return _runCopyFrom(context, job, progress);
    })
    ..register(WireJobType.bufferPublish, (job, progress) {
      return _runPublishBuffer(context, job, progress);
    })
    ..register(WireJobType.pushToMcServer, (job, progress) {
      return _runPushToMcServer(context, job, progress);
    });
}

Future<Map<String, dynamic>> _runCopyFrom(
  ServerContext context,
  JobRecord job,
  JobProgress progress,
) async {
  final version = job.payload[WireKey.version] as String? ?? '';
  if (version.isEmpty) {
    throw StateError('copy_from job is missing its version name.');
  }
  final blob = context.data['blob'] as BlobStore;
  final indexer = context.data['indexer'] as IndexerDatabase;
  progress.report(0.01, 'scanning covered directories');
  final created = await copyFrom(
    store: blob,
    indexer: indexer,
    config: context.config,
    version: version,
    onProgress: (phase, done, total) {
      if (phase == 'scan') {
        progress.report(0.02, 'scanning covered directories');
      } else if (total > 0) {
        progress.report(
          0.05 + 0.9 * (done / total),
          'streaming $done/$total files',
        );
      }
    },
  );
  progress.report(0.98, 'saving version tree');
  return {WireKey.version: version, WireKey.created: created};
}

Future<Map<String, dynamic>> _runPublishBuffer(
  ServerContext context,
  JobRecord job,
  JobProgress progress,
) async {
  final baseVersion = job.payload[WireKey.version] as String? ?? '';
  if (baseVersion.isEmpty) {
    throw StateError('publish_buffer job is missing its base version.');
  }
  final indexer = context.data['indexer'] as IndexerDatabase;
  final blob = context.data['blob'] as BlobStore;
  final buffer = context.data['buffer'] as BufferStore;
  final tasks = buffer.pendingTasks(baseVersion);
  if (tasks.isEmpty) {
    return {WireKey.version: baseVersion, WireKey.applied: 0};
  }
  progress.report(0.01, 'applying ${tasks.length} buffered changes');
  final version = applyTasksAsNewVersion(
    indexer: indexer,
    blob: blob,
    baseVersion: baseVersion,
    tasks: tasks,
    description: 'Published via web UI (${tasks.length} changes)',
    onProgress: (done, total) {
      progress.report(
        0.01 + 0.98 * (done / total),
        'applying changes $done/$total',
      );
    },
  );
  buffer.clear(baseVersion);
  return {WireKey.version: version, WireKey.applied: tasks.length};
}

Future<Map<String, dynamic>> _runPushToMcServer(
  ServerContext context,
  JobRecord job,
  JobProgress progress,
) async {
  final version = job.payload[WireKey.version] as String? ?? '';
  if (version.isEmpty) {
    throw StateError('push_to_mc_server job is missing its version.');
  }
  final indexer = context.data['indexer'] as IndexerDatabase;
  final blob = context.data['blob'] as BlobStore;
  progress.report(0.01, 'copying version $version to the Minecraft directory');
  await copyTo(
    version: version,
    store: blob,
    indexer: indexer,
    deleteMissing: true,
    config: context.config,
    onProgress: (phase, done, total) {
      if (total > 0) {
        progress.report(
          0.01 + 0.98 * (done / total),
          'restoring $done/$total files',
        );
      }
    },
  );
  return {WireKey.version: version};
}
