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
  String get versionViewTitle => '版本视图';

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
  String get errorUnknown => '网络错误，请稍后重试或联系管理员。';
}
