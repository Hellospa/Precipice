import 'package:pre_server/buffer_store.dart';
import 'package:pre_server/file_update.dart';
import 'package:pre_server/job_manager.dart';
import 'package:pre_server/job_store.dart';
import 'package:pre_server/server_context.dart';
import 'package:pre_server/sync.dart';
import 'package:pre_server/version_indexer.dart';
import 'package:share/share.dart';

/// 把后台长操作注册到执行器。任务只接收小 JSON payload（版本 ID / 名称等），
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
    })
    ..register(WireJobType.gcBlobs, (job, progress) {
      return _runGcBlobs(context, job, progress);
    });
}

Future<Map<String, dynamic>> _runCopyFrom(
  ServerContext context,
  JobRecord job,
  JobProgress progress,
) async {
  final version = job.payload[WireKey.version] as String? ?? '';
  final name = job.payload[WireKey.name] as String?;
  if (version.isEmpty) {
    throw StateError('copy_from job is missing its version id.');
  }
  final blob = context.data['blob'] as BlobStore;
  final indexer = context.data['indexer'] as IndexerDatabase;
  progress.report(0.01, 'scanning covered directories');
  final created = await copyFrom(
    store: blob,
    indexer: indexer,
    config: context.config,
    version: version,
    name: name,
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
  return {
    WireKey.version: version,
    WireKey.name: indexer.versionNameOf(version) ?? name ?? version,
    WireKey.created: created,
  };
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
  final state = indexer.snapshotVersionState();
  final String version;
  try {
    // 共享连接时，清空缓冲区放在同一个事务里：版本可见与"任务已消费"
    // 要么一起发生，要么一起回滚，崩溃重启后不会重复发布同一批改动。
    version = indexer.transaction(() {
      final created = applyTasksAsNewVersion(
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
      if (buffer.sharesIndexerDatabase) {
        buffer.clear(baseVersion);
      }
      return created;
    });
  } catch (_) {
    indexer.restoreVersionState(state);
    rethrow;
  }
  if (!buffer.sharesIndexerDatabase) {
    // 测试/离线工具使用独立的 buffer.db，无法加入同一个事务。
    buffer.clear(baseVersion);
  }
  return {
    WireKey.version: version,
    WireKey.name: indexer.versionNameOf(version) ?? version,
    WireKey.applied: tasks.length,
  };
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

/// 标记-清除垃圾回收：先算引用集合（所有保留版本 + 未发布缓冲区），再删除
/// 不在集合里且超过宽限期的 blob。
///
/// 运行在串行任务队列里，普通写接口会被 `ensureNoActiveJob` 拦住；但原始
/// `PUT /api/blobs` 不受该守卫保护，所以还需要宽限期来保护在途上传。
Future<Map<String, dynamic>> _runGcBlobs(
  ServerContext context,
  JobRecord job,
  JobProgress progress,
) async {
  final indexer = context.data['indexer'] as IndexerDatabase;
  final blob = context.data['blob'] as BlobStore;
  final buffer = context.data['buffer'] as BufferStore?;

  progress.report(0.05, 'marking referenced blobs');
  final validVersionIds = {
    for (final node in indexer.versionData) node.version,
  };
  final Set<String> marked;
  final int orphanRows;
  final int orphanBuffers;
  if (validVersionIds.isEmpty) {
    // 版本树为空时不清理孤儿索引/缓冲区，避免元数据异常时误删数据。
    marked = {
      if (buffer != null) ...buffer.referencedHashes(),
    };
    orphanRows = 0;
    orphanBuffers = 0;
  } else {
    final state = indexer.snapshotVersionState();
    try {
      final (rows, buffers) = indexer.transaction(() {
        // 让数据库里的版本元数据与内存缓存一致，再清理孤儿行。
        indexer.saveVersionData();
        final rows = indexer.removeOrphanVersionRows();
        final buffers = buffer?.removeOrphanEntries(validVersionIds) ?? 0;
        return (rows, buffers);
      });
      orphanRows = rows;
      orphanBuffers = buffers;
      marked = {
        ...indexer.referencedBlobHashes(),
        if (buffer != null) ...buffer.referencedHashes(),
      };
    } catch (_) {
      indexer.restoreVersionState(state);
      rethrow;
    }
  }

  final graceHours = (job.payload['graceHours'] as num?)?.toDouble();
  final grace = graceHours == null
      ? const Duration(hours: 24)
      : Duration(milliseconds: (graceHours * 3600000).round());
  progress.report(0.3, 'sweeping unreferenced blobs');
  final result = blob.collectGarbage(
    referencedHashes: marked,
    grace: grace,
  );
  progress.report(1, 'garbage collection finished');
  return {
    WireKey.deletedBlobs: result.deleted,
    WireKey.freedBytes: result.freedBytes,
    WireKey.keptBlobs: result.kept,
    WireKey.skippedBlobs: result.skippedByGrace,
    WireKey.orphanIndexRows: orphanRows,
    'orphanBuffers': orphanBuffers,
  };
}
