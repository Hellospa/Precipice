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
/// | `POST /bootstrap` | `set_password` | `password` | `{token}`（只在还没设密码时可用） |
/// | `POST /bootstrap` | `status` | — | `{hasPassword}`（公开，用来决定首次配置页的入口） |
/// | `POST /api/finder` | `list` | `version?` `path` | `{version, path, defaultSyncMode, elements[]}` |
/// | `POST /api/finder` | `search` | `version?` `path` `query` `scope?` | `{version, path, query, scope, elements[]}` |
/// | `POST /api/finder` | `read` | `version?` `path` | `{version, path, size, binary, tooLarge, content?}` |
/// | `POST /api/finder` | `update` | `version?` `tasks` | `{version, name}`（返回新版本 ID 与显示名） |
/// | `POST /api/buffer` | `update` | `version?` `tasks` | `{version, pending}` |
/// | `POST /api/buffer` | `list` | `version?` | `{buffers[]}` |
/// | `POST /api/buffer` | `publish` | `version?` | `{job}`（202，后台任务） |
/// | `POST /api/buffer` | `discard` | `version?` | `{version, discarded}` |
/// | `PUT /api/blobs/<sha256>` | —（原始二进制 body） | `size?`（query） | `{blobHash, size, existed}` |
/// | `HEAD /api/blobs/<sha256>` | — | `size?`（query） | 200 存在 / 404 不存在 |
/// | `POST /api/jobs` | `get` | `jobId` | `{job}` |
/// | `POST /api/jobs` | `list` | `limit?` | `{jobs[]}` |
/// | `POST /api/version` | `list` | — | `{versions[], currentVersion, currentVersionName}` |
/// | `POST /api/version` | `set_running` | `version`（ID） | `{version, currentVersion, currentVersionName}` |
/// | `POST /api/version` | `delete` | `version`（ID） | `{version, deleted[], currentVersion, currentVersionName}` |
/// | `POST /api/version` | `rename` | `version`（ID） `name` | `{version, name}` |
/// | `POST /api/version` | `gc` | `graceHours?` | `{job}`（202，后台任务） |
/// | `POST /api/version` | `copy_to_base` | `name?` | `{job}`（202，后台任务） |
/// | `POST /api/version` | `push_to_mc_server` | `version` | `{job}`（202，后台任务） |
/// | `POST /api/version` | `diff` | `version?` `baseVersion?` | `{version, baseVersion, counts, operations[]}` |
/// | `POST /api/overview` | `stats` | — | `{startedAt, uptimeSeconds, httpsEnabled, initialized, protocolVersion, currentVersion, versions[], storage, rules, downloads}` |
/// | `POST /api/downloads` | `active` | — | `{active, items[], totalDownloads, totalDownloadBytes, today…, week…, lastDownloadAt}`（下载活动与汇总） |
/// | `POST /api/advanced` | `reauth` | `password` | `{elevatedToken, elevationExpiresAt}` |
/// | `POST /api/advanced` | `info` | `elevatedToken` | `{minecraftDir, coveredDirs[], copyThreadCount, httpsEnabled, currentVersion, currentVersionName}` |
/// | `POST /api/advanced` | `add_covered_dir` | `elevatedToken` `coveredDir` | `{coveredDirs[], created}` |
/// | `POST /api/advanced` | `remove_covered_dir` | `elevatedToken` `coveredDir` | `{coveredDirs[]}` |
/// | `POST /api/advanced` | `set_minecraft_dir` | `elevatedToken` `minecraftDir` | `{minecraftDir}` |
/// | `POST /api/advanced` | `scan_covered_dirs` | `elevatedToken` `minecraftDir?` | `{possibleCoveredDirs: {路径: "must"/"optional"}}` |
/// | `POST /api/advanced` | `set_password` | `elevatedToken` `password` | `{}`（旧 token 作废） |
/// | `POST /api/advanced` | `complete_setup` | `elevatedToken` | `{}`（之后不再引导首次配置） |
/// | `POST /api/advanced` | `copy_from` | `elevatedToken` `name?` | `{job}`（202，后台任务） |
/// | `POST /api/advanced` | `lock` | `elevatedToken?` | `{}` |
/// | `POST /download/version` | `get_current_version` | — | `{currentVersion, currentVersionName}` |
/// | `POST /download/compare` | `download_compare` | `version?` `clientHashs` | `{version, counts, operations[]}` |
/// | `POST /download` | `download` | `version?` `paths[]` | zip 流 |
///
/// ## 搜索文件（`/api/finder` 的 `search`）
///
/// 请求：`{"command": "search", "version": "v1", "path": "mods",
/// "query": "jei", "scope": "subtree"}`。`version` 缺省用当前版本；
/// `path` 是当前目录（`""` / `"/"` 为根）；`query` 必填、不能为空白；
/// `scope` 可省略，缺省 `current`。取值来自 `FileSearchScope`：
///
/// - `global`：当前版本的整个目录树（忽略 `path`）；
/// - `current`：`path` 这一层的直接文件（不递归）；
/// - `subtree`：`path` 及其全部子目录。
///
/// 响应 data：`{"version": ..., "path": ..., "query": ..., "scope": ...,
/// "elements": [{"name": ..., "path": ..., "isDirectory": false,
/// "syncMode": ...}]}`。搜索只返回文件、不返回目录；`name` 是文件名，
/// `path` 是版本内的完整虚拟路径，按文件名做不区分大小写的包含匹配。
///
/// ## 读取文件内容（`/api/finder` 的 `read`）
///
/// `read` 返回指定版本里一个文件的文本内容，供 Web UI 的在线编辑视图使用：
///
/// - `binary: true`：内容是二进制（含 NUL 或不是合法 UTF-8），不返回 `content`；
/// - `tooLarge: true`：超过服务端允许在线编辑的大小上限，不返回 `content`；
/// - 两者都为 false 时 `content` 是 UTF-8 文本，`size` 是原始字节数。
///
/// ## 上传缓冲区（`/api/buffer`）
///
/// `update` 只把任务记进服务端的缓冲区，**不动任何版本快照**：`/api/finder` 的
/// `list` 与 `/download/*` 都看不到它们，客户端自然不会同步。
/// `publish` 会在目标版本快照的基础上生成一个**新版本**（`update-<时间>`）再应用任务，
/// 并把服务端的当前版本指向它 —— 效果等价于直接调用 `/api/finder` 的 `update`，
/// 两条路径都会让版本树多一个节点。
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
  ///
  /// v2：大文件改用 `PUT /api/blobs/<sha256>` 原始二进制流上传，任务用
  /// [FileTaskType.addByHash] / [FileTaskType.modifyByHash] 引用哈希；
  /// `copy_from` / `publish` / `push_to_mc_server` 等长操作改为后台任务。
  ///
  /// v3：`version` 字段改为不可变的版本 ID，新增可改名的显示字段 `name`；
  /// `/download/version` 额外返回 `currentVersionName`。旧客户端把
  /// `currentVersion` 当不透明字符串存取，因此无需改动即可继续工作。
  static const int protocolVersion = 3;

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

  /// 首次配置的公开入口：只在服务端还没设置密码时可用。
  static const String bootstrap = '/bootstrap';

  static const String api = '/api';
  static const String finder = '/api/finder';
  static const String version = '/api/version';
  static const String buffer = '/api/buffer';

  /// 原始二进制 blob 的上传 / 存在性检查入口。
  static const String blobs = '/api/blobs';

  /// 后台任务状态查询入口。
  static const String jobs = '/api/jobs';

  /// 仪表盘用的只读统计：文件数、存储、同步模式分布、运行时长。
  static const String overview = '/api/overview';

  /// 下载统计：正在进行中的下载与历史流量。
  static const String downloads = '/api/downloads';

  /// 高级设置：先用密码换短期提权 token，再执行配置/扫描操作。
  static const String advanced = '/api/advanced';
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

  /// `search` 的文件名关键字（不区分大小写、按包含匹配）。
  static const String query = 'query';

  /// `search` 的搜索范围，取值见 `FileSearchScope`。
  static const String scope = 'scope';

  /// 后台任务相关字段。
  static const String job = 'job';
  static const String jobs = 'jobs';
  static const String id = 'id';
  static const String type = 'type';
  static const String jobId = 'jobId';
  static const String status = 'status';
  static const String progress = 'progress';
  static const String result = 'result';
  static const String errorMessage = 'errorMessage';
  static const String errorCode = 'errorCode';
  static const String createdAt = 'createdAt';
  static const String finishedAt = 'finishedAt';

  /// `PUT /api/blobs/<hash>`：服务端此前是否已有该 blob。
  static const String existed = 'existed';

  /// `POST /api/jobs list`：调用方希望返回的最大条数。
  static const String limit = 'limit';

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

  /// `read` 返回的文本内容（仅当 `binary` / `tooLarge` 都为 false 时存在）。
  static const String content = 'content';

  /// `read`：内容是不是二进制（无法在线编辑）。
  static const String binary = 'binary';

  /// `read`：文件是否超过在线编辑大小上限。
  static const String tooLarge = 'tooLarge';

  /// 文件字节数（`read`）。
  static const String size = 'size';
  static const String defaultSyncMode = 'defaultSyncMode';
  static const String versions = 'versions';
  static const String description = 'description';
  static const String childVersions = 'childVersions';
  static const String timestamp = 'timestamp';
  static const String currentVersion = 'currentVersion';

  /// 当前运行版本的显示名（与 [currentVersion] 的 ID 配对）。
  static const String currentVersionName = 'currentVersionName';

  /// 版本删除结果里对应的显示名列表。
  static const String deletedNames = 'deletedNames';

  /// 垃圾回收任务结果。
  static const String deletedBlobs = 'deletedBlobs';
  static const String freedBytes = 'freedBytes';
  static const String keptBlobs = 'keptBlobs';
  static const String skippedBlobs = 'skippedBlobs';
  static const String orphanIndexRows = 'orphanIndexRows';

  /// GC 宽限期（小时）：无引用但修改时间在宽限期内的 blob 暂不删除。
  static const String gcGraceHours = 'graceHours';

  /// `/api/overview`：服务启动时间与运行秒数。
  static const String startedAt = 'startedAt';
  static const String uptimeSeconds = 'uptimeSeconds';

  /// `/api/overview`：单个版本的文件数、总字节数、同步模式分布、
  /// 一级目录文件数与最大文件。
  static const String files = 'files';
  static const String bytes = 'bytes';
  static const String sync = 'sync';
  static const String topDirs = 'topDirs';
  static const String largestFile = 'largestFile';

  /// `/api/overview`：blob 存储合计。
  static const String storage = 'storage';
  static const String blobs = 'blobs';
  static const String referencedBytes = 'referencedBytes';
  static const String dedupRatio = 'dedupRatio';

  /// `/api/overview`：同步策略摘要。
  static const String rules = 'rules';
  static const String defaultMode = 'defaultMode';
  static const String count = 'count';

  /// `/api/overview`：协议版本，客户端可据此判断字段是否齐全。
  static const String protocolVersion = 'protocolVersion';

  /// `/api/overview` 的 `downloads` 与 `/api/downloads active` 的字段：
  /// 进行中的下载、历史次数/流量。
  static const String downloads = 'downloads';
  static const String active = 'active';
  static const String items = 'items';
  static const String totalBytes = 'totalBytes';
  static const String totalDownloads = 'totalDownloads';
  static const String totalDownloadBytes = 'totalDownloadBytes';
  static const String todayDownloads = 'todayDownloads';
  static const String todayDownloadBytes = 'todayDownloadBytes';
  static const String weekDownloads = 'weekDownloads';
  static const String weekDownloadBytes = 'weekDownloadBytes';
  static const String lastDownloadAt = 'lastDownloadAt';

  /// `delete` 实际删掉的版本 ID（含被删的根版本）。
  static const String deleted = 'deleted';
  static const String baseVersion = 'baseVersion';
  static const String coveredDirs = 'coveredDirs';

  /// 单个覆盖目录（`add_covered_dir` / `remove_covered_dir`）。
  static const String coveredDir = 'coveredDir';

  /// 高级设置：服务端 Minecraft 目录。
  static const String minecraftDir = 'minecraftDir';

  /// 高级设置：copyFrom 的并行线程数。
  static const String copyThreadCount = 'copyThreadCount';

  /// 高级设置：服务端是否启用了 HTTPS。
  static const String httpsEnabled = 'httpsEnabled';

  /// `/api/overview`：服务端的配置文件是不是现成的。
  ///
  /// `false` 表示这次启动时没找到 `config.toml`，服务端自己生成了一份默认
  /// 配置（密码、下载码是随机的，`minecraftDir` 还是空的）。服务端能跑，但还
  /// 没配好，UI 应该引导用户先把首次配置走完。旧服务端没有这个字段，按 `true`
  /// 处理。
  static const String initialized = 'initialized';

  /// `/api/overview`：密码是否还是自动生成的默认值。
  ///
  /// `true` 表示密码从没改过（`config.toml` 里 `passwordChanged = false`），
  /// UI 要提示“这个密码没改过，很容易被未经授权的人利用”。旧服务端没有这个
  /// 字段，按 `false` 处理，不会误报。
  static const String passwordIsDefault = 'passwordIsDefault';

  /// `scan_covered_dirs` 的返回：可选的同步目录（相对路径 -> 建议的同步模式）。
  static const String possibleCoveredDirs = 'possibleCoveredDirs';

  /// `/bootstrap status`：服务端是否已经设置过管理员密码。
  static const String hasPassword = 'hasPassword';

  /// 高级设置：密码二次验证后签发的短期 token。
  static const String elevatedToken = 'elevatedToken';

  /// 高级设置：短期 token 的过期时间（ISO-8601）。
  static const String elevationExpiresAt = 'elevationExpiresAt';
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

  /// `/bootstrap`：服务端还没设密码时，用它设置第一个管理员密码。
  static const String bootstrapSetPassword = 'set_password';

  /// `/bootstrap`：公开查询服务端有没有设置过密码（首次配置页用来决定
  /// 是「设置密码」还是「输入当前密码」）。
  static const String bootstrapStatus = 'status';
  static const String fileList = 'list';
  static const String fileSearch = 'search';
  static const String fileRead = 'read';
  static const String fileUpdate = 'update';

  /// `/api/buffer` 的命令：追加任务、查看缓冲区、发布到版本、丢弃。
  static const String bufferUpdate = 'update';
  static const String bufferList = 'list';
  static const String bufferPublish = 'publish';
  static const String bufferDiscard = 'discard';

  static const String jobGet = 'get';
  static const String jobList = 'list';

  static const String versionList = 'list';
  static const String versionSetRunning = 'set_running';
  static const String versionDelete = 'delete';
  static const String versionCopyToBase = 'copy_to_base';
  static const String versionPushToMcServer = 'push_to_mc_server';
  static const String versionDiff = 'diff';

  /// 只改显示名，版本 ID 与所有引用保持不变。
  static const String versionRename = 'rename';

  /// 标记-清除垃圾回收（后台任务）。
  static const String versionGc = 'gc';

  /// `/api/overview` 的统计命令。
  static const String overviewStats = 'stats';

  /// `/api/downloads`：只看正在进行的下载，供仪表盘高频轮询。
  static const String downloadsActive = 'active';
  static const String downloadCurrentVersion = 'get_current_version';
  static const String download = 'download';
  static const String downloadGetCoveredDir = 'get_covered_dirs';
  static const String downloadCompare = 'download_compare';

  /// `/api/advanced` 的命令：二次验证、读取配置、管理覆盖目录、改 Minecraft 目录、执行 copyFrom。
  static const String advancedReauth = 'reauth';
  static const String advancedInfo = 'info';
  static const String advancedAddCoveredDir = 'add_covered_dir';
  static const String advancedRemoveCoveredDir = 'remove_covered_dir';
  static const String advancedSetMinecraftDir = 'set_minecraft_dir';
  static const String advancedCopyFrom = 'copy_from';
  static const String advancedLock = 'lock';

  /// 首次配置：把新密码写回 `config.toml`（旧的登录/提权 token 全部作废）。
  static const String advancedSetPassword = 'set_password';

  /// 首次配置：扫描 Minecraft 目录，返回建议同步的目录与模式。
  static const String advancedScanCoveredDirs = 'scan_covered_dirs';

  /// 首次配置：标记服务端已经配好（之后登录不再引导首次配置）。
  static const String advancedCompleteSetup = 'complete_setup';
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

  /// 有后台任务正在排队或执行，写操作暂时拒绝；客户端应等待任务结束后重试。
  static const String jobInProgress = 'job_in_progress';

  /// 原始上传的字节内容与 URL 里的 SHA-256 不一致。
  static const String hashMismatch = 'hash_mismatch';

  /// 原始上传的字节数与声明（Content-Length / size）不一致。
  static const String sizeMismatch = 'size_mismatch';

  /// 高级设置：密码验证已过期或没带提权 token，需要重新输入密码。
  static const String reauthRequired = 'reauth_required';

  /// `/bootstrap`：服务端已经有密码了，不再接受首次配置请求。
  static const String alreadyConfigured = 'already_configured';
}

/// `/api/jobs` 的 job.type 取值。
abstract final class WireJobType {
  static const String copyFrom = 'copy_from';
  static const String bufferPublish = 'publish_buffer';
  static const String pushToMcServer = 'push_to_mc_server';
  static const String gcBlobs = 'gc_blobs';
}

/// `/api/jobs` 的 job.status 取值。
abstract final class WireJobStatus {
  static const String queued = 'queued';
  static const String running = 'running';
  static const String succeeded = 'succeeded';
  static const String failed = 'failed';

  static const Set<String> terminal = {succeeded, failed};
}

/// 服务端 `resources/config.toml` 里的键名。
abstract final class WireConfig {
  static const String password = 'password';

  /// 密码是否已经改过：`false` 表示还是首次启动自动生成的默认密码。
  ///
  /// 由服务端维护（生成默认配置时写 `false`，`set_password` 改成 `true`）；
  /// 手工改了密码但没动这个键时会被保守地当成“还没改”。缺省按 `true` 处理。
  static const String passwordChanged = 'passwordChanged';

  static const String downloadCode = 'downloadCode';
  static const String maxDownloadPackCount = 'maxDownloadPackCount';
  static const String minecraftDir = 'minecraftDir';
  static const String coveredDirs = 'coveredDirs';
  static const String copyThreadCount = 'copyThreadCount';

  /// HTTPS 配置表 `[https]`。没有这张表、或 `enabled` 不为 true 时走 HTTP。
  static const String https = 'https';

  /// `[https]` 表的字段名。
  static const String enabled = 'enabled';
  static const String certFile = 'certFile';
  static const String keyFile = 'keyFile';
  static const String keyPassword = 'keyPassword';
}

/// pcli ↔ pre_server 控制通道的参数名。
abstract final class WireControl {
  static const String portEnv = 'PCLI_CONTROL_PORT';
  static const String tokenEnv = 'PCLI_CONTROL_TOKEN';
}
