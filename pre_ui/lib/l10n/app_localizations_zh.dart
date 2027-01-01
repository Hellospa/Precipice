// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get loginTitle => '登录仪表盘';

  @override
  String get loginButton => '登录';

  @override
  String get loginTextNormal => '登录以访问仪表盘';

  @override
  String get loginTextError => '管理员密码错误';

  @override
  String get loginTextEmpty => '请输入管理员密码';

  @override
  String get loginTextSuccess => '登录成功，欢迎回来！';

  @override
  String get loginTextfieldPlaceholder => '请输入管理员密码';

  @override
  String get managerGo => '前往';

  @override
  String get managerSearch => '搜索';

  @override
  String get managerHintDirectoryPath => '输入目录路径';

  @override
  String get managerHintSearchFile => '在当前目录中搜索文件';

  @override
  String get managerHintSearchGlobal => '在全部目录中搜索文件';

  @override
  String get managerHintSearchSubtree => '搜索当前层及所有下层目录';

  @override
  String get managerSearchEmpty => '没有找到匹配的文件';

  @override
  String get managerSearchScopeGlobal => '全局';

  @override
  String get managerSearchScopeCurrent => '本层';

  @override
  String get managerSearchScopeSubtree => '下层';

  @override
  String get managerSearchScopeGlobalTip => '搜索当前版本的整个目录树';

  @override
  String get managerSearchScopeCurrentTip => '只搜索当前层的文件，不含子目录';

  @override
  String get managerSearchScopeSubtreeTip => '搜索当前层及所有下层目录';

  @override
  String managerFileFromPath(String path) {
    return '来自 $path';
  }

  @override
  String get managerToolModeFolder => '目录模式';

  @override
  String get managerToolModeSearch => '搜索模式';

  @override
  String get managerToolGo => '跳转到路径';

  @override
  String get managerToolSearch => '搜索文件';

  @override
  String get managerToolRefresh => '刷新';

  @override
  String get managerToolUpload => '上传';

  @override
  String get managerToolUndo => '撤销';

  @override
  String get managerToolRedo => '重做';

  @override
  String get managerSplitHint => '拖动调整左右宽度，双击恢复默认';

  @override
  String get editorSave => '保存';

  @override
  String get editorSaved => '已加入待上传列表，点「上传」后生效。';

  @override
  String get editorClose => '关闭';

  @override
  String get editorBinaryMessage => '二进制文件无法编辑';

  @override
  String get editorBinaryHint => '请在本地使用对应的工具打开。';

  @override
  String get editorTooLargeMessage => '文件过大，暂不支持在线编辑。';

  @override
  String get editorLoadFailed => '无法读取文件内容。';

  @override
  String get editorRetry => '重试';

  @override
  String get editorUnsavedTitle => '放弃修改？';

  @override
  String get editorUnsavedMessage => '当前修改还没保存，关闭后会丢失。';

  @override
  String get editorDiscard => '放弃修改';

  @override
  String get sidebarManager => '管理器';

  @override
  String get sidebarDashboard => '仪表盘';

  @override
  String get sidebarSettings => '设置';

  @override
  String get settingsTitle => '设置';

  @override
  String get settingsSubtitle => '这些偏好只保存在当前设备，不会同步到其他设备。';

  @override
  String get settingsGeneralSection => '通用';

  @override
  String get settingsEditorSection => '编辑器';

  @override
  String get settingsAccountSection => '账户';

  @override
  String get settingsDangerSection => '危险操作';

  @override
  String get settingsLanguageTitle => '界面语言';

  @override
  String settingsLanguageHint(String language) {
    return '切换后整个界面立即生效。当前显示：$language。';
  }

  @override
  String get settingsLanguageSystem => '跟随系统';

  @override
  String get settingsEditorFontSizeTitle => '字号';

  @override
  String get settingsEditorFontSizeHint => '只影响右侧文本编辑器，默认 12 px。';

  @override
  String get settingsFontSizeDecrease => '减小字号';

  @override
  String get settingsFontSizeIncrease => '增大字号';

  @override
  String get settingsEditorLineHeightTitle => '行高';

  @override
  String get settingsEditorLineHeightHint => '代码行的垂直间距，默认 1.4。';

  @override
  String get settingsEditorFontWeightTitle => '字体粗细';

  @override
  String get settingsEditorFontWeightHint => '编辑器正文的字重，默认常规。';

  @override
  String get settingsEditorFontWeightRegular => '常规';

  @override
  String get settingsEditorFontWeightBold => '粗体';

  @override
  String get settingsEditorLineCountTitle => '行号';

  @override
  String get settingsEditorLineCountHint => '在编辑器左侧显示行号。';

  @override
  String get settingsEditorPreview => '预览';

  @override
  String get settingsLogoutTitle => '退出登录';

  @override
  String get settingsLogoutHint => '清除本机登录令牌，需要重新输入管理员密码。';

  @override
  String get settingsLogoutConfirmTitle => '退出登录？';

  @override
  String get settingsLogoutConfirmMessage =>
      '退出后需要重新输入管理员密码；尚未上传的改动和未保存的编辑会丢失。';

  @override
  String get settingsLogoutConfirm => '退出登录';

  @override
  String get settingsResetTitle => '重置所有设置';

  @override
  String get settingsResetHint => '恢复语言和编辑器的默认值，不会影响文件。';

  @override
  String get settingsResetConfirmTitle => '重置所有设置？';

  @override
  String get settingsResetConfirmMessage =>
      '界面语言会恢复为跟随系统，编辑器的字号、行高、字体粗细和行号会恢复默认。不会退出登录，也不会影响文件或待上传的改动。';

  @override
  String get settingsResetConfirm => '重置';

  @override
  String get settingsResetDone => '已恢复默认设置。';

  @override
  String get settingsAdvancedSection => '高级';

  @override
  String get settingsAdvancedLockedTitle => '需要管理员密码';

  @override
  String get settingsAdvancedLockedHint => '点击解锁高级操作';

  @override
  String get settingsAdvancedLockedValue => '验证后显示';

  @override
  String get settingsAdvancedUnlockTitle => '验证管理员密码';

  @override
  String get settingsAdvancedUnlockMessage =>
      '高级操作会直接修改服务端配置或触发目录扫描。请输入管理员密码重新验证。';

  @override
  String get settingsAdvancedPasswordLabel => '管理员密码';

  @override
  String get settingsAdvancedUnlockAction => '解锁';

  @override
  String get settingsAdvancedWrongPassword => '管理员密码错误，请重试。';

  @override
  String get settingsAdvancedSessionExpired => '验证已过期，请重新输入管理员密码。';

  @override
  String get settingsAdvancedLoading => '正在读取服务端配置…';

  @override
  String get settingsAdvancedMinecraftDirTitle => 'Minecraft 目录';

  @override
  String get settingsAdvancedMinecraftDirHint => 'copyFrom 从这里读取文件。';

  @override
  String get settingsAdvancedEdit => '修改';

  @override
  String get settingsAdvancedCoveredDirsTitle => '覆盖目录（coveredDirs）';

  @override
  String get settingsAdvancedCoveredDirsHint => '下一次 copyFrom 只扫描这些子目录。';

  @override
  String get settingsAdvancedManage => '管理';

  @override
  String get settingsAdvancedEmptyDirs => '还没有覆盖目录。';

  @override
  String get settingsAdvancedRunCopyFromTitle => '重新扫描并生成版本';

  @override
  String get settingsAdvancedRunCopyFromHint =>
      '按当前配置执行一次 copyFrom；不会自动设为运行版本。';

  @override
  String get settingsAdvancedRun => '执行';

  @override
  String get settingsAdvancedRunning => '扫描中…';

  @override
  String get settingsAdvancedCopyFromConfirmTitle => '重新扫描并生成版本？';

  @override
  String settingsAdvancedCopyFromConfirmMessage(String path) {
    return '将扫描「$path」下的覆盖目录，并把内容写入新版本。文件较多时可能需要几分钟；生成后不会自动设为运行版本。';
  }

  @override
  String settingsAdvancedCopyFromDone(String version) {
    return '已生成版本 $version，可在管理器刷新版本树查看。';
  }

  @override
  String get settingsAdvancedCopyFromUnchanged => '内容没有变化，未生成新版本。';

  @override
  String get settingsAdvancedSessionTitle => '高级权限';

  @override
  String get settingsAdvancedSessionHint => '已验证，10 分钟后自动锁定。';

  @override
  String get settingsAdvancedLock => '锁定';

  @override
  String get settingsAdvancedDirsDialogTitle => '覆盖目录';

  @override
  String get settingsAdvancedDirInputHint => '例如 config 或 shaderpacks';

  @override
  String get settingsAdvancedAdd => '添加';

  @override
  String get settingsAdvancedDone => '完成';

  @override
  String get settingsAdvancedRemove => '移除';

  @override
  String get settingsAdvancedKeepOneDir => '至少保留一个覆盖目录。';

  @override
  String get settingsAdvancedMinecraftDirDialogTitle => '修改 Minecraft 目录';

  @override
  String get settingsAdvancedMinecraftDirInputHint => '服务端上的目录路径';

  @override
  String get settingsAdvancedSave => '保存';

  @override
  String get settingsAdvancedDirSaved => '已更新 Minecraft 目录。';

  @override
  String get settingsAdvancedInvalidInput => '输入不合法：目录不存在或路径包含不允许的内容。';

  @override
  String get settingsAdvancedNotFound => '目标不存在，请刷新后重试。';

  @override
  String get settingsAdvancedNetworkError => '无法连接服务端，请检查服务是否运行。';

  @override
  String get settingsAdvancedFailed => '操作失败，请稍后重试。';

  @override
  String get settingsAdvancedTimeout => '请求超时。服务端可能仍在执行，请稍后在版本树确认。';

  @override
  String get versionViewTitle => '版本视图';

  @override
  String get unknownVersion => '未知版本';

  @override
  String get versionRunning => '运行中';

  @override
  String get versionMenuSetRunning => '设为运行版本';

  @override
  String get versionMenuDelete => '删除此版本及后续版本';

  @override
  String get versionMenuRename => '重命名版本';

  @override
  String get versionRenameTitle => '重命名版本';

  @override
  String get versionRenameLabel => '显示名称';

  @override
  String get versionRenameConfirm => '重命名';

  @override
  String get versionRenameInvalid => '名称不能为空，且不能超过 80 个字符。';

  @override
  String versionRenameSuccess(String name) {
    return '已重命名为「$name」。';
  }

  @override
  String get versionDeleteTitle => '删除版本';

  @override
  String versionDeleteMessage(String version, int total) {
    return '将删除「$version」以及由它派生出的所有版本，共 $total 个。删除后无法恢复。';
  }

  @override
  String versionDeleteMessageSingle(String version) {
    return '将删除版本「$version」。删除后无法恢复。';
  }

  @override
  String get versionDeleteRunningWarning => '当前运行版本也在删除范围内，删除后运行版本会回退到最近的存活版本。';

  @override
  String get versionDeleteConfirm => '删除';

  @override
  String versionDeleteSuccess(int count) {
    return '已删除 $count 个版本。';
  }

  @override
  String versionSetRunningSuccess(String version) {
    return '已将「$version」设为运行版本。';
  }

  @override
  String get syncModeMust => '必须';

  @override
  String get syncModeOptional => '可选';

  @override
  String get syncModeIgnore => '忽略';

  @override
  String get syncModeMustTip => '客户端必须同步此文件';

  @override
  String get syncModeOptionalTip => '客户端不会自动同步此文件';

  @override
  String get syncModeIgnoreTip => '客户端不会同步此文件';

  @override
  String get dropOverlayTitle => '拖拽文件到此处';

  @override
  String get dropOverlayHint => '支持任意文件类型；大文件以原始二进制流上传。';

  @override
  String get tileMenuOpen => '打开';

  @override
  String get tileMenuGoUp => '返回上级';

  @override
  String get tileMenuSyncMode => '同步模式';

  @override
  String get tileMenuActions => '操作';

  @override
  String get tileMenuEdit => '编辑';

  @override
  String get tileMenuCopyPath => '复制路径';

  @override
  String get tileMenuCopied => '已复制路径到剪贴板';

  @override
  String get tileMenuDelete => '删除';

  @override
  String get tileMenuDeleteFile => '删除文件';

  @override
  String get tileMenuDeleteDirectory => '删除目录';

  @override
  String tileMenuDeleteFileHint(String name) {
    return '确定删除「$name」吗？删除只会加入待上传列表，点「上传」后才会生效。';
  }

  @override
  String tileMenuDeleteDirectoryHint(String name) {
    return '确定删除目录「$name」吗？该目录下的所有文件都会一并删除。删除只会加入待上传列表，点「上传」后才会生效。';
  }

  @override
  String errorNetwork(String serverUrl) {
    return '无法连接“$serverUrl”，请检查网络或服务器状态。';
  }

  @override
  String errorTimeout(String serverUrl) {
    return '连接“$serverUrl”超时，请稍后重试。';
  }

  @override
  String get errorNotFound => '路径不存在，请检查路径。';

  @override
  String get errorServer => '服务器内部错误，请稍后重试或联系管理员。';

  @override
  String get errorBadRequest => '请求参数有误，请检查参数。';

  @override
  String get errorUnauthorized => '未授权，请重新登录。';

  @override
  String get errorAlreadyAuthenticated => '当前会话已经登录。';

  @override
  String get errorUnknown => '网络错误，请稍后重试或联系管理员。';

  @override
  String get updateTitle => '上传更新';

  @override
  String get updateToBuffer => '上传至缓冲区';

  @override
  String get updateToBufferTip => '上传至缓冲区后，客户端不会立即同步文件；发布缓冲区会生成一个新版本，之后才会生效。';

  @override
  String get updateToBufferSuccess => '已上传至缓冲区；发布后会生成新版本，客户端随后同步。';

  @override
  String get updateToVersion => '上传至版本';

  @override
  String get updateToVersionTip => '上传会基于当前版本生成一个新版本，客户端会立即同步新版本的文件。';

  @override
  String get updateToVersionSuccess => '已生成新版本，客户端会立即同步。';

  @override
  String get bufferTitle => '缓冲区';

  @override
  String bufferVersion(String version) {
    return '版本 $version';
  }

  @override
  String bufferPendingCount(int count) {
    return '$count 项待发布';
  }

  @override
  String get bufferEmpty => '当前版本没有待发布的改动。';

  @override
  String get bufferPublish => '发布';

  @override
  String get bufferDiscard => '丢弃';

  @override
  String get bufferPublishTitle => '发布到新版本';

  @override
  String bufferPublishMessage(int count, String version) {
    return '将基于版本 $version 生成一个新版本，并写入 $count 项改动。客户端会立即同步。';
  }

  @override
  String get bufferDiscardTitle => '丢弃缓冲改动';

  @override
  String bufferDiscardMessage(int count) {
    return '将丢弃 $count 项还没发布的改动，且无法恢复。';
  }

  @override
  String bufferPublishSuccess(int count, String version) {
    return '已把 $count 项改动发布到新版本 $version。';
  }

  @override
  String bufferDiscardSuccess(int count) {
    return '已丢弃 $count 项缓冲改动。';
  }

  @override
  String get bufferOperationAdd => '新增';

  @override
  String get bufferOperationModify => '修改';

  @override
  String get bufferOperationDelete => '删除';

  @override
  String get bufferOperationRename => '重命名';

  @override
  String get bufferOperationChangeSyncMode => '同步模式';

  @override
  String get dashboardSubtitle => '服务器运行概览';

  @override
  String get dashboardAutoRefresh => '自动刷新 60s';

  @override
  String get dashboardRefresh => '刷新';

  @override
  String get dashboardServiceRunning => '服务运行中';

  @override
  String get dashboardServiceError => '服务连接异常';

  @override
  String get dashboardCopyAddress => '复制服务地址';

  @override
  String get dashboardAddressCopied => '服务地址已复制';

  @override
  String get dashboardDriftTitle => '有更新的版本未设为运行中';

  @override
  String get dashboardViewDiff => '查看差异';

  @override
  String get dashboardCurrentVersion => '当前运行版本';

  @override
  String get dashboardRunning => '运行中';

  @override
  String get dashboardPending => '待发布改动';

  @override
  String get dashboardNoPending => '没有未发布改动';

  @override
  String get dashboardVersionCountLabel => '版本总数';

  @override
  String get dashboardNoVersions => '还没有版本';

  @override
  String get dashboardStorage => '仓库体积';

  @override
  String get dashboardStorageUnknown => '等待服务端统计';

  @override
  String get dashboardTimeline => '版本时间线';

  @override
  String get dashboardViewAll => '查看全部';

  @override
  String get dashboardTypeSync => '同步';

  @override
  String get dashboardTypeWeb => '网页更新';

  @override
  String get dashboardTypeOther => '版本';

  @override
  String get dashboardDiffTitle => '运行版本 vs 最新版本';

  @override
  String get dashboardDiffCompare => '在 Manager 中对比';

  @override
  String get dashboardDiffAdd => '新增';

  @override
  String get dashboardDiffModify => '修改';

  @override
  String get dashboardDiffDelete => '删除';

  @override
  String get dashboardDiffUnchanged => '未变';

  @override
  String get dashboardDiffUpToDate => '当前运行版本已是最新。';

  @override
  String get dashboardDiffUnavailable => '暂时无法读取差异。';

  @override
  String get dashboardStatus => '服务端状态';

  @override
  String get dashboardNormal => '正常';

  @override
  String get dashboardStatusRuntime => '运行状态';

  @override
  String get dashboardStatusUptime => '已运行';

  @override
  String get dashboardStatusAccess => '访问方式';

  @override
  String get dashboardStatusIndex => '索引';

  @override
  String get dashboardStatusPolicy => '同步策略';

  @override
  String get dashboardStatusStarted => '启动时间';

  @override
  String get dashboardPendingAction => '在 Manager 中发布或丢弃';

  @override
  String get dashboardComposition => '内容构成';

  @override
  String get dashboardEmptyBody => '先在高级设置里执行 copyFrom，再发布一个版本。';

  @override
  String get dashboardOpenManager => '打开 Manager';

  @override
  String get dashboardLoadFailed => '仪表盘加载失败';

  @override
  String get dashboardRetry => '重试';

  @override
  String get dashboardJustNow => '刚刚';

  @override
  String get dashboardRootDir => '根目录';

  @override
  String get dashboardStatsUnavailable => '统计接口暂不可用';

  @override
  String dashboardLastUpdated(String time) {
    return '最后更新 $time';
  }

  @override
  String dashboardDriftBody(String version, int files) {
    final intl.NumberFormat filesNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String filesString = filesNumberFormat.format(files);

    return '$version 比当前版本多 $filesString 个文件，客户端仍会同步旧内容。';
  }

  @override
  String dashboardDriftBodyNoCount(String version) {
    return '$version 比当前版本更新，客户端仍会同步旧内容。';
  }

  @override
  String dashboardFiles(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 个文件';
  }

  @override
  String dashboardPendingCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 处';
  }

  @override
  String dashboardPendingDetail(int versions, String time) {
    final intl.NumberFormat versionsNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String versionsString = versionsNumberFormat.format(versions);

    return '$versionsString 个版本 · $time';
  }

  @override
  String dashboardVersionCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 个';
  }

  @override
  String dashboardLatest(String time) {
    return '最新 $time';
  }

  @override
  String dashboardStorageDetail(String saved, int blobs) {
    final intl.NumberFormat blobsNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String blobsString = blobsNumberFormat.format(blobs);

    return '去重节省 $saved% · $blobsString 个 blob';
  }

  @override
  String dashboardTimelineFooter(int count, String earliest) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '共 $countString 个版本 · 最早 $earliest';
  }

  @override
  String dashboardDescSyncedFrom(String name) {
    return '从 $name 同步';
  }

  @override
  String dashboardDescWebUpdate(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '网页编辑 · $countString 处改动';
  }

  @override
  String dashboardDescPublished(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '发布 $countString 处改动';
  }

  @override
  String dashboardDiffNote(int files) {
    final intl.NumberFormat filesNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String filesString = filesNumberFormat.format(files);

    return '最新版本共 $filesString 个文件，差异相对运行版本。';
  }

  @override
  String dashboardIndexDetail(int versions, int files) {
    final intl.NumberFormat versionsNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String versionsString = versionsNumberFormat.format(versions);
    final intl.NumberFormat filesNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String filesString = filesNumberFormat.format(files);

    return '$versionsString 个版本 · $filesString 条记录';
  }

  @override
  String dashboardPolicyDetail(String mode, int rules) {
    final intl.NumberFormat rulesNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String rulesString = rulesNumberFormat.format(rules);

    return '默认 $mode · $rulesString 条规则';
  }

  @override
  String dashboardCompositionLargest(String size, String percent) {
    return '最大文件 $size，占版本体积 $percent%';
  }

  @override
  String dashboardCompositionModes(String mode) {
    return '全部为 $mode 模式';
  }

  @override
  String dashboardOtherDirs(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '其他 $countString';
  }

  @override
  String dashboardMinutesAgo(int minutes) {
    final intl.NumberFormat minutesNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String minutesString = minutesNumberFormat.format(minutes);

    return '$minutesString 分钟前';
  }

  @override
  String dashboardHoursAgo(int hours) {
    final intl.NumberFormat hoursNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String hoursString = hoursNumberFormat.format(hours);

    return '$hoursString 小时前';
  }

  @override
  String dashboardDaysAgo(int days) {
    final intl.NumberFormat daysNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String daysString = daysNumberFormat.format(days);

    return '$daysString 天前';
  }

  @override
  String dashboardUptimeDays(int days, int hours) {
    final intl.NumberFormat daysNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String daysString = daysNumberFormat.format(days);
    final intl.NumberFormat hoursNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String hoursString = hoursNumberFormat.format(hours);

    return '$daysString 天 $hoursString 小时';
  }

  @override
  String dashboardUptimeHours(int hours, int minutes) {
    final intl.NumberFormat hoursNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String hoursString = hoursNumberFormat.format(hours);
    final intl.NumberFormat minutesNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String minutesString = minutesNumberFormat.format(minutes);

    return '$hoursString 小时 $minutesString 分钟';
  }

  @override
  String dashboardUptimeMinutes(int minutes) {
    final intl.NumberFormat minutesNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String minutesString = minutesNumberFormat.format(minutes);

    return '$minutesString 分钟';
  }

  @override
  String dashboardPort(String port) {
    return '端口 $port';
  }

  @override
  String get dashboardNoRunningVersion => '未设置运行版本';

  @override
  String get dashboardDownloads => '下载活动';

  @override
  String get dashboardDownloadsIdle => '当前空闲';

  @override
  String get dashboardNoActiveDownloads => '当前没有正在进行的下载';

  @override
  String get dashboardDownloadsToday => '今日';

  @override
  String get dashboardDownloadsWeek => '近 7 天';

  @override
  String get dashboardDownloadsTotal => '累计';

  @override
  String get dashboardDownloadsEmpty => '还没有下载记录';

  @override
  String dashboardDownloading(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '下载中 $countString';
  }

  @override
  String dashboardDownloadCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString 次';
  }

  @override
  String dashboardMoreActive(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '还有 $countString 个';
  }

  @override
  String dashboardLastDownload(String time) {
    return '最近下载 $time';
  }

  @override
  String get setupTitle => '首次配置';

  @override
  String get setupSubtitle => '服务端刚生成了一份默认配置。按下面几步配好，就可以开始同步了。';

  @override
  String get setupBootstrapTitle => '设置管理员密码';

  @override
  String get setupBootstrapHint => '服务端还没有设置密码。设一个至少 8 位的密码，之后用它登录和二次验证。';

  @override
  String get setupBootstrapAction => '设置并继续';

  @override
  String get setupUnlockTitle => '输入当前管理员密码';

  @override
  String get setupUnlockHint => '高级配置需要验证密码，验证后 10 分钟内有效。';

  @override
  String get setupUnlockAction => '验证';

  @override
  String get setupPasswordDefaultWarning =>
      '当前密码是服务端首次启动时自动生成的，一直没有改过。默认密码就写在 config.toml 里，能读到这个文件的人都能登录，务必换成只有你知道的密码。';

  @override
  String get setupPasswordNew => '新密码（至少 8 位）';

  @override
  String get setupPasswordConfirm => '再输一次新密码';

  @override
  String get setupPasswordMismatch => '两次输入的密码不一致。';

  @override
  String get setupDirSection => 'Minecraft 目录';

  @override
  String get setupDirHint =>
      '选到 versions/<实例名> 这一层，例如 D:\\Pcl\\.minecraft\\versions\\1.20.1-Forge';

  @override
  String get setupDirsSection => '要同步的目录';

  @override
  String get setupDirsHint => '打勾的目录会加入同步列表：「必须」是不同步就玩不了的目录，「可选」由你自己决定。';

  @override
  String get setupDirsRescan => '重新扫描';

  @override
  String get setupDirsEmpty => '没有扫描到可同步的目录。';

  @override
  String get setupDirsCovered => '已在同步';

  @override
  String get setupScanSection => '生成第一个版本';

  @override
  String get setupScanHint => '扫描 Minecraft 目录，把文件存进服务端，并把它设为当前版本。';

  @override
  String get setupScanAction => '开始扫描';

  @override
  String setupScanDone(String version) {
    return '已生成版本 $version，并设为当前版本。';
  }

  @override
  String get setupDoneSection => '配置完成';

  @override
  String get setupDoneHint => '首次配置已经完成，之后可以在管理器里同步文件，在设置里调整同步选项。';

  @override
  String setupStepCounter(int index, int total) {
    return '第 $index 步 / 共 $total 步';
  }

  @override
  String get setupContinue => '继续';

  @override
  String get setupSkip => '稍后再说';

  @override
  String get setupFinish => '进入管理器';
}
