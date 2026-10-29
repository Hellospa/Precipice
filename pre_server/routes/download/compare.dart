import 'package:dart_frog/dart_frog.dart';
import 'package:pre_server/protocol.dart';
import 'package:pre_server/server_context.dart';
import 'package:pre_server/version_compare.dart';
import 'package:pre_server/version_indexer.dart';
import 'package:share/share.dart';

/// `POST /download/compare` —— 客户端哈希清单 vs 服务端某个版本。
///
/// 请求：
///
/// ```jsonc
/// {"command": "download_compare", "version": "v1",
///  "clientHashs": {"mods/a.jar": "<sha256>", ...}}
/// ```
///
/// 响应：`{"ok": true, "data": {version, counts, operations[]}}`，形状见
/// `share/lib/wire.dart` 的"对比结果"。`operations` 只列**要动手**的三种操作
/// （`add` / `modify` / `delete`），客户端照着它去 `POST /download` 取文件即可。
///
/// 客户端第一次跑（还没有 `precipiceData/file-hashes.json`）时传空对象，
/// 结果就是"全都 add"，等价于"先下一份完整版本"——不需要另开一个端点。
Future<Response> onRequest(RequestContext context) =>
    handleWire(() => _handle(context));

Future<Response> _handle(RequestContext context) async {
  final request = await WireRequest.read(context);
  if (request.command != WireCommand.downloadCompare) {
    throw WireException.invalidCommand('Unknown command: ${request.command}');
  }
  final serverContext = request.context.read<ServerContext>();
  final indexer = serverContext.data['indexer'] as IndexerDatabase;

  final version = resolveVersion(indexer, request.requestedVersion);
  if (indexer.listFiles(version).isEmpty) {
    throw WireException.notFound('Version not found: $version');
  }

  final clientHashs = _readClientHashs(request);
  final report = compareClientHashes(
    indexer: indexer,
    version: version,
    clientHashs: clientHashs,
  );
  return wireOk(report.toJson());
}

/// 从请求体里读 `clientHashs`：必须是 `{path: sha256}` 对象。
///
/// 路径走 [requireVirtualPath]（拒绝 `..` 之类越界片段），哈希统一去空白、转小写 ——
/// 服务端索引里存的就是小写十六进制，大写或带空格的输入不该被判成"内容不同"。
Map<String, String> _readClientHashs(WireRequest request) {
  final raw = request.body[WireKey.clientHashs];
  if (raw is! Map) {
    throw WireException.invalidArgument(
      'Missing "${WireKey.clientHashs}" (expected an object of path -> hash).',
    );
  }

  final hashs = <String, String>{};
  for (final entry in raw.entries) {
    final key = entry.key;
    final value = entry.value;
    if (key is! String || value is! String) {
      throw WireException.invalidArgument(
        '"${WireKey.clientHashs}" must be an object of path -> hash strings.',
      );
    }
    final path = requireVirtualPath(key);
    if (path.isEmpty) {
      throw WireException.invalidArgument(
        'Empty path in "${WireKey.clientHashs}".',
      );
    }
    final hash = value.trim().toLowerCase();
    if (hash.isEmpty) {
      throw WireException.invalidArgument(
        'Empty hash for "$path" in "${WireKey.clientHashs}".',
      );
    }
    hashs[path] = hash;
  }
  return hashs;
}
