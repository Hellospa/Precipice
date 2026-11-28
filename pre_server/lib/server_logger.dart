import 'dart:io';

/// 简单日志器：控制台（stdout）+ 文件双写。
///
/// - 控制台输出走 stdout，pcli 会透传显示，因此 pcli 终端里能看到同样的日志；
/// - 文件按天轮转，保存在 `<工作目录>/logs/server-YYYY-MM-DD.log`。
class ServerLogger {
  ServerLogger._();

  /// 全局日志器实例。
  static final ServerLogger instance = ServerLogger._();

  static const _logDir = 'logs';
  static const _maxBodyLength = 2000;

  IOSink? _fileSink;
  String _currentDate = '';

  /// 写一条日志（同时输出到控制台和文件）。
  void log(String message, {String level = 'INFO'}) {
    final now = DateTime.now();
    final line = '${_timestamp(now)} [$level] $message';
    print(line);
    _writeToFile(line, now);
  }

  /// 记录一次 HTTP 请求：方法、route、状态码、耗时和请求体。
  void logRequest({
    required String method,
    required String path,
    required String query,
    required int status,
    required int durationMs,
    required String body,
  }) {
    final target = query.isEmpty ? path : '$path?$query';
    final buffer = StringBuffer('$method $target -> $status (${durationMs}ms)');
    final safeBody = _sanitizeBody(body);
    if (safeBody.isNotEmpty) {
      buffer.write(' body=$safeBody');
    }
    log(buffer.toString(), level: status >= 500 ? 'ERROR' : 'INFO');
  }

  /// 内部错误日志：记录服务器内部异常（异常对象和堆栈）。
  void insideLog(String message, {Object? error, StackTrace? stackTrace}) {
    final buffer = StringBuffer(message);
    if (error != null) {
      buffer.write('\n$error');
    }
    if (stackTrace != null) {
      buffer.write('\n$stackTrace');
    }
    log(buffer.toString(), level: 'ERROR');
  }

  /// 刷新并关闭日志文件（在服务器关闭钩子里调用）。
  void close() {
    _fileSink?.close();
    _fileSink = null;
  }

  String _timestamp(DateTime now) {
    String pad(int value) => value.toString().padLeft(2, '0');
    return '${now.year}-${pad(now.month)}-${pad(now.day)} '
        '${pad(now.hour)}:${pad(now.minute)}:${pad(now.second)}.'
        '${now.millisecond.toString().padLeft(3, '0')}';
  }

  void _writeToFile(String line, DateTime now) {
    try {
      final date = now.toIso8601String().substring(0, 10);
      if (date != _currentDate) {
        _currentDate = date;
        _fileSink?.close();
        Directory(_logDir).createSync(recursive: true);
        _fileSink = File(
          '$_logDir/server-$date.log',
        ).openWrite(mode: FileMode.append);
      }
      _fileSink?.writeln(line);
    } catch (_) {
      // 文件写入失败不影响服务运行。
    }
  }

  /// 截断过长 body，并对 password / token / authorization 字段脱敏，
  /// 避免把敏感信息写进日志文件。
  String _sanitizeBody(String body) {
    if (body.isEmpty) return '';
    var text = body.length > _maxBodyLength
        ? '${body.substring(0, _maxBodyLength)}...<truncated>'
        : body;
    for (final key in ['password', 'token', 'elevatedToken', 'authorization']) {
      text = text.replaceAllMapped(
        RegExp('"$key"\\s*:\\s*"[^"]*"', caseSensitive: false),
        (_) => '"$key":"***"',
      );
    }
    return text;
  }
}

/// 全局日志器实例。
final serverLogger = ServerLogger.instance;
