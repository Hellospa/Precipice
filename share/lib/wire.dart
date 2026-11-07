/// 四端（pre_server / pre_ui / pcli / precipice-client）共用的通信参数。
///
/// 这是**手写**的常量文件，不是生成物：Dart 侧（服务端 + UI）直接用这些常量；
/// Go 的 `pre_server/CLI/pcli.go` 与 Java 的 `LoadingSync.java` 各自把用到的那几个
/// 字面量写在本地（数量很少），改协议时照着这张表一起改。
///
/// ## 约定
///
/// 鉴权：一个头、一种方案 —— `Authorization: Bearer <token>`。
/// - admin：`POST /login` 用 `config.toml` 的 `password` 换来的 token，用于 `/api/*`；
/// - download：`config.toml` 的 `downloadCode`，用于 `/download/*`。
///
/// 信封：
/// ```jsonc
/// {"ok": true,  "data": ...}
/// {"ok": false, "error": {"code": "invalid_argument", "message": "..."}}
/// ```
/// 客户端一律按 `error.code` 判定，不要匹配 `message` 文案。
///
/// 请求体：`{"command": "<snake_case>", ...参数}`，参数平铺在顶层、`camelCase`。
/// 单数 [WireKey.path] 是一个路径，复数 [WireKey.paths] 是路径数组。
///
/// ## 端点
///
/// | 端点 | command | 参数 | data |
/// | --- | --- | --- | --- |
/// | `POST /login` | `login` | `password` | `{token}` |
/// | `POST /api/finder` | `list` | `version?` `path` | `{version, path, defaultSyncMode, elements[]}` |
/// | `POST /api/finder` | `update` | `version?` `tasks` | `{version}` |
/// | `POST /api/buffer` | `update` | `version?` `tasks` | `{version, pending}` |
/// | `POST /api/buffer` | `list` | `version?` | `{buffers[]}` |
/// | `POST /api/buffer` | `publish` | `version?` | `{version, applied}` |
/// | `POST /api/buffer` | `discard` | `version?` | `{version, discarded}` |
/// | `POST /api/version` | `list` | — | `{versions[]}` |
/// | `POST /api/version` | `copy_to_base` | `version?` | `{version, created}` |
/// | `POST /api/version` | `push_to_mc_server` | `version` | `{version}` |
/// | `POST /api/version` | `diff` | `version?` `baseVersion?` | `{version, baseVersion, counts, operations[]}` |
/// | `POST /download/version` | `get_current_version` | — | `{currentVersion}` |
/// | `POST /download/compare` | `download_compare` | `version?` `clientHashs` | `{version, counts, operations[]}` |
/// | `POST /download` | `download` | `version?` `paths[]` | zip 流 |
///
/// ## 上传缓冲区（`/api/buffer`）
///
/// `update` 只把任务记进服务端的缓冲区，**不动任何版本快照**：`/api/finder` 的
/// `list` 与 `/download/*` 都看不到它们，客户端自然不会同步。
/// `publish` 再把缓冲区里的任务应用到一个版本（效果等价于直接调用
/// `/api/finder` 的 `update`），之后客户端对比时才看得到这些改动。
///
/// `list` 的 `buffers[]` 每项是
/// `{version, pending, updatedAt, tasks[]}`，`tasks[]` 每项是
/// `{path, operation, name?, syncMode?}`：`operation` 沿用 `FileTaskType` 的名字
/// （`add` / `modify` / `delete` / `rename` / `changeSyncMode`），
/// `rename` 的 `name` 是新名字，`changeSyncMode` 的 `syncMode` 是目标模式。
///
/// 同一路径的多次上传按「最后一次为准」归并，所以反复上传同一批文件不会让
/// 缓冲区膨胀；`discard` 直接丢弃某个版本的缓冲区。
///
/// ## 对比结果（`diff` / `download_compare`）的形状
///
/// ```jsonc
/// {
///   "version": "v2",              // 目标版本
///   "baseVersion": "v1",          // 基线版本；跟客户端哈希对比时没有这个字段
///   "counts": {"add": 3, "modify": 1, "delete": 2,
///              "unchanged": 500, "ignored": 4, "kept": 6},
///   "operations": [               // 只列"要动手"的，按 path 排序
///     {"path": "mods/a.jar", "operation": "add", "syncMode": "must", "blobHash": "…"},
///     {"path": "mods/b.jar", "operation": "modify", "syncMode": "must", "blobHash": "…"},
///     {"path": "mods/c.jar", "operation": "delete", "syncMode": "must"}
///   ]
/// }
/// ```
///
/// `operation` 与 `FileTaskType` 同名：`add`（目标有、基线没有）、`modify`（都有但内容不同）、
/// `delete`（基线有、目标没有）。`syncMode` 决定动不动：`ignore` 一律不动，
/// `optional` 只补缺失（不覆盖、不删除），`must` 三者都动。
library;

/// 顶层标量与鉴权方案。
abstract final class Wire {
  /// 协议版本；不兼容改动时递增。
  ///
  /// v1：键名统一（`version` / `paths` / `name` / `childVersions` /
  /// `downloadCode` …），响应信封化，鉴权头统一为 Bearer。
  static const int protocolVersion = 1;

  /// Dart Frog 后端默认端口（与 pcli 的 `--backend-port`、UI 的 baseUrl 一致）。
  static const int defaultServerPort = 9000;

  /// pcli 管理接口默认端口。
  static const int defaultManagementPort = 8080;

  /// 鉴权请求头名。
  static const String authHeader = 'Authorization';

  /// 鉴权方案名。
  static const String authScheme = 'Bearer';

  /// 直接拼进请求头的值前缀。
  static const String bearerPrefix = 'Bearer ';
}

/// 接口路径。
abstract final class WireEndpoint {
  static const String login = '/login';
  static const String api = '/api';
  static const String finder = '/api/finder';
  static const String version = '/api/version';
  static const String buffer = '/api/buffer';
  static const String download = '/download';
  static const String downloadVersion = '/download/version';
  static const String downloadList = '/download/list';
  static const String downloadCompare = '/download/compare';
  static const String health = '/health';
  static const String shutdown = '/shutdown';
}

/// 请求/响应里的字段名。
abstract final class WireKey {
  static const String command = 'command';
  static const String ok = 'ok';
  static const String data = 'data';
  static const String error = 'error';
  static const String code = 'code';
  static const String message = 'message';
  static const String token = 'token';
  static const String password = 'password';
  static const String version = 'version';
  static const String path = 'path';
  static const String paths = 'paths';
  static const String tasks = 'tasks';

  /// 缓冲区：还没发布的任务数（`update` / `list`）。
  static const String pending = 'pending';

  /// 缓冲区：记录最近一次上传的时间（`list`）。
  static const String updatedAt = 'updatedAt';

  /// 缓冲区：`list` 返回的记录数组。
  static const String buffers = 'buffers';

  /// 缓冲区：`publish` 实际应用的任务数。
  static const String applied = 'applied';

  /// 缓冲区：`discard` 丢弃的任务数。
  static const String discarded = 'discarded';

  static const String elements = 'elements';
  static const String name = 'name';
  static const String isDirectory = 'isDirectory';
  static const String syncMode = 'syncMode';
  static const String defaultSyncMode = 'defaultSyncMode';
  static const String versions = 'versions';
  static const String description = 'description';
  static const String childVersions = 'childVersions';
  static const String timestamp = 'timestamp';
  static const String currentVersion = 'currentVersion';
  static const String baseVersion = 'baseVersion';
  static const String coveredDirs = 'coveredDirs';
  static const String created = 'created';
  static const String diff = 'diff';
  static const String clientHashs = 'clientHashs';

  /// 对比结果：要动手的操作列表 + 各类计数。
  static const String operations = 'operations';
  static const String operation = 'operation';
  static const String counts = 'counts';
  static const String blobHash = 'blobHash';

  /// `counts` 里的键（前三个与 [operations] 里的 `operation` 同值）。
  static const String countAdd = 'add';
  static const String countModify = 'modify';
  static const String countDelete = 'delete';
  static const String unchanged = 'unchanged';
  static const String ignored = 'ignored';
  static const String kept = 'kept';
}

/// POST 请求里的 `command` 取值。
abstract final class WireCommand {
  static const String login = 'login';
  static const String fileList = 'list';
  static const String fileUpdate = 'update';

  /// `/api/buffer` 的命令：追加任务、查看缓冲区、发布到版本、丢弃。
  static const String bufferUpdate = 'update';
  static const String bufferList = 'list';
  static const String bufferPublish = 'publish';
  static const String bufferDiscard = 'discard';

  static const String versionList = 'list';
  static const String versionCopyToBase = 'copy_to_base';
  static const String versionPushToMcServer = 'push_to_mc_server';
  static const String versionDiff = 'diff';
  static const String downloadCurrentVersion = 'get_current_version';
  static const String download = 'download';
  static const String downloadGetCoveredDir = 'get_covered_dirs';
  static const String downloadCompare = 'download_compare';
}

/// 错误响应里的 `error.code` 取值。
abstract final class WireError {
  static const String methodNotAllowed = 'method_not_allowed';
  static const String invalidCommand = 'invalid_command';
  static const String invalidArgument = 'invalid_argument';
  static const String invalidCredentials = 'invalid_credentials';
  static const String alreadyAuthenticated = 'already_authenticated';
  static const String unauthorized = 'unauthorized';
  static const String notFound = 'not_found';
  static const String notConfigured = 'not_configured';
  static const String tooManyFiles = 'too_many_files';
  static const String blobMissing = 'blob_missing';
  static const String internalError = 'internal_error';
}

/// 服务端 `resources/config.toml` 里的键名。
abstract final class WireConfig {
  static const String password = 'password';
  static const String downloadCode = 'downloadCode';
  static const String maxDownloadPackCount = 'maxDownloadPackCount';
  static const String minecraftDir = 'minecraftDir';
  static const String coveredDirs = 'coveredDirs';
  static const String copyThreadCount = 'copyThreadCount';
}

/// pcli ↔ pre_server 控制通道的参数名。
abstract final class WireControl {
  static const String portEnv = 'PCLI_CONTROL_PORT';
  static const String tokenEnv = 'PCLI_CONTROL_TOKEN';
}
