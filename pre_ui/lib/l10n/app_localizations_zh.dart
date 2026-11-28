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
  String get dropOverlayHint => '支持任意文件类型，超过 100MB 的文件暂不支持。';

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
}
