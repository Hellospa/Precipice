/// 服务端统一的通信信封与参数解析。
///
/// 所有 JSON 接口都遵守同一套形状（键名来自 `share/lib/wire.dart`）：
///
/// ```json
/// 成功: {"ok": true,  "data": ...}
/// 失败: {"ok": false, "error": {"code": "invalid_argument", "message": "..."}}
/// ```
///
/// 请求体统一是 `{"command": "<取值>", ...参数}`，参数一律平铺在顶层，
/// 同名参数在四个端只有一个拼写。
library;

import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/version_indexer.dart';
import 'package:share/share.dart';

/// 成功信封：`{"ok": true, "data": <payload>}`。
Response wireOk(Object? data, {int statusCode = HttpStatus.ok}) {
  return Response.json(
    statusCode: statusCode,
    body: {WireKey.ok: true, WireKey.data: data},
  );
}

/// 失败信封：`{"ok": false, "error": {"code": <code>, "message": <message>}}`。
Response wireFail(int statusCode, String code, String message) {
  return Response.json(
    statusCode: statusCode,
    body: {
      WireKey.ok: false,
      WireKey.error: {WireKey.code: code, WireKey.message: message},
    },
  );
}

/// 业务错误：在 handler 里抛出，由 [handleWire] 统一转成失败信封。
class WireException implements Exception {
  /// 通用构造：[statusCode] HTTP 状态码，[code] 走 [WireError] 里的取值。
  WireException(this.statusCode, this.code, this.message);

  /// 参数缺失/非法（400 `invalid_argument`）。
  WireException.invalidArgument(String message)
    : this(HttpStatus.badRequest, WireError.invalidArgument, message);

  /// 命令不认识（400 `invalid_command`）。
  WireException.invalidCommand(String message)
    : this(HttpStatus.badRequest, WireError.invalidCommand, message);

  /// 资源不存在（404 `not_found`）。
  WireException.notFound(String message)
    : this(HttpStatus.notFound, WireError.notFound, message);

  /// 缺少或错误的凭证（401 `unauthorized`）。
  WireException.unauthorized(String message)
    : this(HttpStatus.unauthorized, WireError.unauthorized, message);

  /// 方法不是 POST（405 `method_not_allowed`）。
  WireException.methodNotAllowed()
    : this(
        HttpStatus.methodNotAllowed,
        WireError.methodNotAllowed,
        'Only POST is allowed.',
      );

  /// 建议回给客户端的 HTTP 状态码。
  final int statusCode;

  /// 错误码，取值来自 [WireError]。
  final String code;

  /// 人类可读的错误说明（不用于程序判断）。
  final String message;

  @override
  String toString() => 'WireException($statusCode $code: $message)';
}

/// 包住 handler：把 [WireException] 变成失败信封，其余异常变成 500。
Future<Response> handleWire(FutureOr<Response> Function() body) async {
  try {
    return await body();
  } on WireException catch (error) {
    return wireFail(error.statusCode, error.code, error.message);
  } catch (error) {
    // 具体异常已由上层日志中间件记录，这里只回一个不泄漏细节的 500。
    return wireFail(
      HttpStatus.internalServerError,
      WireError.internalError,
      'Internal server error: ${error.runtimeType}',
    );
  }
}

/// 解析后的 POST 请求体。
///
/// 只负责“把请求变成可读的参数”，参数名全部取自 [WireKey]。
///
/// 三种取内容的方式，按需要挑：
///
/// ```dart
/// final request = await WireRequest.read(context);
/// request.rawBody;                          // 客户端发来的原始 JSON 文本
/// request.body;                             // 整个解析后的 Map
/// request.optionalString(WireKey.version);  // 单个字段（推荐，带校验）
/// ```
class WireRequest {
  WireRequest._(this.context, this.rawBody, this._body);

  /// 请求上下文（`read` 得到，可直接用来取 `ServerContext`）。
  final RequestContext context;

  /// 客户端发来的**原始 body 文本**（未经解析），排查问题时用。
  final String rawBody;

  /// 解析后的整个请求体。
  ///
  /// 只读：需要改内容就自己拷一份，避免误改后续逻辑看到的数据。
  /// 取单个字段优先用 [optionalString] / [requiredString] 这些带校验的方法。
  Map<String, dynamic> get body => UnmodifiableMapView(_body);

  final Map<String, dynamic> _body;

  /// 校验方法、解析 JSON、取出 command；任何一步不合法都抛 [WireException]。
  static Future<WireRequest> read(RequestContext context) async {
    if (context.request.method != HttpMethod.post) {
      throw WireException.methodNotAllowed();
    }
    // dart_frog 会缓存 body，所以这里读完，日志中间件/后续逻辑再读也没问题。
    final raw = await context.request.body();
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      throw WireException.invalidArgument('Request body must be valid JSON.');
    }
    if (decoded is! Map<String, dynamic>) {
      throw WireException.invalidArgument(
        'Request body must be a JSON object.',
      );
    }
    final command = decoded[WireKey.command];
    if (command is! String || command.trim().isEmpty) {
      throw WireException.invalidArgument(
        'Missing "${WireKey.command}" in request body.',
      );
    }
    return WireRequest._(context, raw, decoded);
  }

  /// 请求里的命令（调用前 [read] 已保证存在）。
  String get command => _body[WireKey.command] as String;

  /// 可选的字符串参数；空串按“未提供”处理。
  String? optionalString(String key) {
    final value = _body[key];
    if (value is! String) {
      return null;
    }
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  /// 必填的字符串参数。
  String requiredString(String key) {
    final value = optionalString(key);
    if (value == null) {
      throw WireException.invalidArgument('Missing or empty "$key".');
    }
    return value;
  }

  /// 字节数组参数（JSON 里是 `[0, 255, ...]`）。
  List<int> requiredBytes(String key) {
    final value = _body[key];
    if (value is! List) {
      throw WireException.invalidArgument(
        'Missing "$key" (expected byte array).',
      );
    }
    final bytes = <int>[];
    for (final item in value) {
      if (item is! int || item < 0 || item > 255) {
        throw WireException.invalidArgument('"$key" must only contain bytes.');
      }
      bytes.add(item);
    }
    return bytes;
  }

  /// 字符串数组参数。
  List<String> requiredStringList(String key) {
    final value = _body[key];
    if (value is! List) {
      throw WireException.invalidArgument(
        'Missing "$key" (expected string array).',
      );
    }
    final items = <String>[];
    for (final item in value) {
      if (item is! String) {
        throw WireException.invalidArgument(
          '"$key" must only contain strings.',
        );
      }
      items.add(item);
    }
    return items;
  }

  /// 请求里的版本；没给时由 [resolveVersion] 兜底。
  String? get requestedVersion => optionalString(WireKey.version);
}

/// 解析请求里的版本标识。
///
/// 版本字段现在的标准取值是不可变 ID；为了兼容旧客户端/旧缓存里存的显示名，
/// 找不到同 ID 的版本时再按显示名查一次，命中就换成对应 ID。两个都找不到时
/// 原样返回，让调用方按“版本不存在”处理。
///
/// 请求里没给版本时：优先用索引的 currentVersion，否则兜底 'default'。
String resolveVersion(IndexerDatabase indexer, String? requested) {
  final trimmed = requested?.trim();
  if (trimmed != null && trimmed.isNotEmpty) {
    final byId = indexer.findVersion(trimmed);
    if (byId != null) {
      return byId.version;
    }
    final byName = indexer.findVersionByName(trimmed);
    if (byName != null) {
      return byName.version;
    }
    return trimmed;
  }
  final current = indexer.currentVersion.trim();
  if (current.isNotEmpty) {
    return current;
  }
  return 'default';
}

/// 把虚拟路径规范化为 `a/b/c` 形式（'' 表示根）；含 `..` 这类越界片段时返回 null。
///
/// 路径只用来查索引，不会拼到文件系统上，但仍然拒绝 `..`，
/// 免得它进到 zip 条目名里变成 zip-slip。
String? normalizeVirtualPath(String raw) {
  final segments = <String>[];
  for (final segment in raw.replaceAll(r'\', '/').trim().split('/')) {
    if (segment.isEmpty || segment == '.') {
      continue;
    }
    if (segment == '..') {
      return null;
    }
    segments.add(segment);
  }
  return segments.join('/');
}

/// 同 [normalizeVirtualPath]，但越界路径直接作为 400 抛出。
String requireVirtualPath(String raw) {
  final normalized = normalizeVirtualPath(raw);
  if (normalized == null) {
    throw WireException.invalidArgument('Invalid path: $raw');
  }
  return normalized;
}
