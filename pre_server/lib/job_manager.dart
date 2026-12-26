import 'dart:async';

import 'package:pre_server/job_store.dart';
import 'package:pre_server/protocol.dart';
import 'package:pre_server/server_logger.dart';
import 'package:share/share.dart';

/// 后台任务处理函数：返回写入 `job.result` 的 JSON 对象。
typedef JobHandler =
    Future<Map<String, dynamic>> Function(
      JobRecord job,
      JobProgress progress,
    );

/// 交给任务处理函数的进度上报器。
class JobProgress {
  JobProgress._(this._manager, this.jobId);

  final JobManager _manager;
  final int jobId;

  /// [fraction] 为 0..1。message 是给人看的当前阶段说明。
  void report(double fraction, [String? message]) {
    _manager._report(jobId, fraction, message);
  }
}

/// 单进程后台任务执行器：持久化在 [JobStore]，同一时间只跑一个任务。
///
/// 长操作（copy_from / publish / push_to_mc_server）先入队，HTTP 请求立刻返回
/// job。这里用串行队列避免两个写任务同时改同一份版本索引；普通写接口在执行
/// 期间由 `ensureNoActiveJob` 暂拒新的写请求。
class JobManager {
  JobManager(this.store);

  final JobStore store;
  final Map<String, JobHandler> _handlers = {};
  bool _pumping = false;
  bool _closed = false;

  void register(String type, JobHandler handler) {
    _handlers[type] = handler;
  }

  /// 启动时调用：上次进程退出时还 queued/running 的任务标记为失败，
  /// 不自动重放可能有副作用的写操作。
  int recoverInterrupted() {
    return store.failUnfinished('Server restarted before the job finished.');
  }

  bool get hasActive => !_closed && store.isOpen && store.hasUnfinished;

  JobRecord? getJob(int id) => store.isOpen ? store.getJob(id) : null;

  List<JobRecord> recent({int limit = 50}) =>
      store.isOpen ? store.recent(limit: limit) : const [];

  /// 入队并立即返回记录。任务会在当前同步调用栈结束后由微任务开始执行。
  JobRecord enqueue(String type, Map<String, dynamic> payload) {
    if (_closed) {
      throw StateError('JobManager has been shut down.');
    }
    if (!_handlers.containsKey(type)) {
      throw StateError('No handler registered for job type "$type".');
    }
    store.pruneFinished();
    final id = store.createJob(type: type, payload: payload);
    final job = store.getJob(id)!;
    _schedule();
    return job;
  }

  void _schedule() {
    if (_closed || _pumping) {
      return;
    }
    _pumping = true;
    Future<void>.microtask(_pump);
  }

  Future<void> _pump() async {
    try {
      while (!_closed) {
        final job = store.claimNextQueued();
        if (job == null) {
          break;
        }
        final handler = _handlers[job.type];
        if (handler == null) {
          store.fail(
            job.id,
            message: 'No handler registered for job type "${job.type}".',
            code: WireError.internalError,
          );
          continue;
        }
        try {
          final result = await handler(job, JobProgress._(this, job.id));
          if (!_closed) {
            store.succeed(job.id, result);
          }
        } on WireException catch (error) {
          if (!_closed) {
            store.fail(job.id, message: error.message, code: error.code);
          }
        } catch (error, stackTrace) {
          serverLogger.insideLog(
            'job ${job.id} (${job.type}) failed',
            error: error,
            stackTrace: stackTrace,
          );
          if (!_closed) {
            store.fail(
              job.id,
              message: error.toString(),
              code: WireError.internalError,
            );
          }
        }
      }
    } finally {
      _pumping = false;
      if (!_closed && store.isOpen && store.hasUnfinished) {
        _schedule();
      }
    }
  }

  void _report(int id, double fraction, String? message) {
    if (_closed || !store.isOpen) {
      return;
    }
    store.updateProgress(id, fraction, message);
  }

  /// 测试 / CLI 用：等当前队列全部跑完。
  Future<void> waitForIdle() async {
    while (store.isOpen && (_pumping || store.hasUnfinished)) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  /// 测试用：等待某个任务到达终态。
  Future<JobRecord> waitForJob(int id) async {
    while (true) {
      final job = store.getJob(id);
      if (job == null) {
        throw StateError('Job $id does not exist.');
      }
      if (job.isTerminal) {
        return job;
      }
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  /// 服务关闭：未完成任务明确记为 failed 并关闭任务库。
  void shutdown() {
    if (_closed) {
      return;
    }
    _closed = true;
    if (store.isOpen) {
      store.failUnfinished('Server shut down before the job finished.');
      store.close();
    }
  }
}
