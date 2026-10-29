/// 文件在同步时的取舍策略。
///
/// 枚举下标就是它在索引里的存储形式（`files.sync_mode` 列，取值 0 / 1 / 2），
/// 名字（`must` / `optional` / `ignore`）就是线协议里的取值：
/// 客户端用 `SyncMode.values.byName(...)` 解析 `syncMode` 字段，
/// `changeSyncMode` 任务里携带的也是这个名字。
///
/// 服务端把这些状态全部存在索引库（`base/indexer/indexer.db`）里：
/// 每个文件的模式在 `files.sync_mode`，全局默认在 `sync_settings`，
/// 按文件名匹配的规则在 `sync_rules`——不再有独立的内存副本。
enum SyncMode { must, optional, ignore }
