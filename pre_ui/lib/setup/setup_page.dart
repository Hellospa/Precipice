import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pre_ui/core/api/advanced_repository.dart';
import 'package:pre_ui/core/api/api_exception.dart';
import 'package:pre_ui/core/api/auth_repository.dart';
import 'package:pre_ui/core/api/version_repository.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/login/grid.dart';
import 'package:pre_ui/settings/settings_widgets.dart';
import 'package:pre_ui/utils/message_service.dart';
import 'package:pre_ui/utils/pcolors.dart';

/// 服务端首次配置页。
///
/// 和登录页同一套视觉：网格背景 + 半透明卡片；一次只显示一个设置项，填好按
/// 回车或「继续」切到下一项，避免把所有表单一次性堆在面前。
///
/// 流程：
/// 1. 服务端没有密码时先设一个（有密码就直接输当前密码解锁）；
/// 2. Minecraft 目录；
/// 3. 扫描出来的同步目录多选；
/// 4. 首次扫描生成版本并设为当前版本；
/// 5. 完成 → 进管理器。
///
/// 所有写操作都走 `/api/advanced`，需要先用管理员密码换提权 token；只剩
/// 「首次设密码」走公开的 `/bootstrap`。
class SetupPage extends StatefulWidget {
  const SetupPage({
    super.key,
    this.advancedRepository,
    this.versionRepository,
    this.authRepository,
    this.initialPassword,
  });

  /// 测试注入用；为空时使用真实仓库。
  final AdvancedRepository? advancedRepository;
  final VersionRepository? versionRepository;
  final AuthRepository? authRepository;

  /// 登录页刚输入的密码。带过来可以直接换提权 token，不用再问一遍。
  final String? initialPassword;

  @override
  State<SetupPage> createState() => _SetupPageState();
}

/// 当前停在哪个界面。
enum _Stage { loading, password, unlock, dir, dirs, scan, done }

class _SetupPageState extends State<SetupPage> {
  late final AdvancedRepository _advanced =
      widget.advancedRepository ?? AdvancedRepository();
  late final VersionRepository _versions =
      widget.versionRepository ?? VersionRepository();
  late final AuthRepository _auth = widget.authRepository ?? AuthRepository();

  final TextEditingController _newPassword = TextEditingController();
  final TextEditingController _confirmPassword = TextEditingController();
  final TextEditingController _currentPassword = TextEditingController();
  final TextEditingController _dir = TextEditingController();

  /// 没有输入框的步骤靠它接住回车，等价于点「继续」。
  final FocusNode _primaryFocus = FocusNode();

  /// 设置密码时，回车从「新密码」跳到「再输一次」。
  final FocusNode _confirmFocus = FocusNode();

  _Stage _stage = _Stage.loading;
  bool _hasPassword = false;
  String? _token;
  AdvancedInfo? _info;
  Map<String, String>? _candidates;
  final Set<String> _selected = {};
  String? _createdVersion;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void dispose() {
    _newPassword.dispose();
    _confirmPassword.dispose();
    _currentPassword.dispose();
    _dir.dispose();
    _primaryFocus.dispose();
    _confirmFocus.dispose();
    super.dispose();
  }

  /// 有输入框的步骤让输入框拿焦点（回车走 onSubmitted）；没有输入框的步骤
  /// 把焦点交给外层 Focus，回车由 CallbackShortcuts 接住，等价于点「继续」。
  static bool _hasTextField(_Stage stage) =>
      stage == _Stage.password || stage == _Stage.unlock || stage == _Stage.dir;

  /// 切换步骤，并在需要的时候把焦点交给外层 Focus。
  void _setStage(_Stage stage) {
    if (!mounted) {
      return;
    }
    setState(() => _stage = stage);
    if (_hasTextField(stage)) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _primaryFocus.requestFocus();
      }
    });
  }

  // --------------------------------------------------------------------------
  // 动作
  // --------------------------------------------------------------------------

  /// 统一处理“忙”标记和接口错误，避免每个按钮都抄一遍 try/catch。
  Future<void> _run(Future<void> Function() action) async {
    if (_busy) {
      return;
    }
    setState(() => _busy = true);
    try {
      await action();
    } on ApiException catch (error) {
      if (mounted) {
        MsgStackData().pushError(error);
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  /// 进页面先问服务端有没有密码，决定第一步是设密码还是输密码。
  Future<void> _start() async {
    await _run(() async {
      final hasPassword = await _auth.hasPassword();
      _hasPassword = hasPassword;
      final initial = widget.initialPassword;
      if (hasPassword && initial != null && initial.isNotEmpty) {
        await _unlockWith(initial);
      } else if (mounted) {
        setState(() {
          _stage = hasPassword ? _Stage.unlock : _Stage.password;
        });
      }
    });
  }

  Future<void> _unlockWith(String password) async {
    final session = await _advanced.reauth(password);
    _token = session.token;
    await _loadInfo();
    await _scan();
    _setStage(_Stage.dir);
  }

  Future<void> _loadInfo() async {
    final token = _token;
    if (token == null) {
      return;
    }
    final info = await _advanced.info(token);
    if (!mounted) {
      return;
    }
    setState(() {
      _info = info;
      if (_dir.text.isEmpty) {
        _dir.text = info.minecraftDir;
      }
    });
  }

  Future<void> _scan() async {
    final token = _token;
    final dir = _dir.text.trim();
    if (token == null || dir.isEmpty) {
      return;
    }
    final candidates = await _advanced.scanCoveredDirs(
      token,
      minecraftDir: dir,
    );
    if (!mounted) {
      return;
    }
    final covered = _info?.coveredDirs.toSet() ?? const <String>{};
    setState(() {
      _candidates = candidates;
      _selected
        ..clear()
        ..addAll([
          for (final entry in candidates.entries)
            if (entry.value == SyncModes.must && !covered.contains(entry.key))
              entry.key,
        ]);
    });
  }

  /// 第 1 步：服务端还没有密码，设置第一个。
  Future<void> _submitPassword() async {
    final l10n = AppLocalizations.of(context);
    final next = _newPassword.text;
    if (next.length < 8 || next != _confirmPassword.text) {
      MsgStackData().push(MessageType.warn, l10n.setupPasswordMismatch);
      return;
    }

    await _run(() async {
      await _auth.setInitialPassword(next);
      _newPassword.clear();
      _confirmPassword.clear();
      await _unlockWith(next);
    });
  }

  /// 服务端已经有密码时，先输当前密码换提权 token。
  Future<void> _submitUnlock() async {
    final password = _currentPassword.text;
    if (password.isEmpty) {
      return;
    }
    await _run(() => _unlockWith(password));
  }

  /// 第 2 步：保存 Minecraft 目录，顺手扫一遍候选目录。
  Future<void> _submitDir() async {
    final token = _token;
    final value = _dir.text.trim();
    if (token == null || value.isEmpty) {
      return;
    }
    await _run(() async {
      final saved = await _advanced.setMinecraftDir(token, value);
      if (!mounted) {
        return;
      }
      _dir.text = saved;
      await _loadInfo();
      await _scan();
      _setStage(_Stage.dirs);
    });
  }

  /// 第 3 步：把勾选的目录加进 coveredDirs。
  Future<void> _submitDirs() async {
    final token = _token;
    if (token == null) {
      return;
    }
    final names = _selected.toList()..sort();
    await _run(() async {
      for (final name in names) {
        await _advanced.addCoveredDir(token, name);
      }
      if (!mounted) {
        return;
      }
      setState(() => _selected.clear());
      await _loadInfo();
      _setStage(_Stage.scan);
    });
  }

  /// 第 4 步：首次扫描生成版本，并设为服务端当前版本。
  Future<void> _firstScan() async {
    final token = _token;
    if (token == null) {
      return;
    }
    await _run(() async {
      final result = await _advanced.copyFrom(token);
      if (result.version.isNotEmpty) {
        // copy_from 只建版本，不设 current；不设的话客户端拿到的当前版本是空的。
        await _versions.setRunning(result.version);
      }
      if (!mounted) {
        return;
      }
      _createdVersion = result.name.isEmpty ? result.version : result.name;
      _setStage(_Stage.done);
    });
  }

  /// 完成：告诉服务端已经配好了（下次登录不再被拦到向导里），然后进管理器。
  Future<void> _finish() async {
    final token = _token;
    if (token != null) {
      await _run(() => _advanced.completeSetup(token));
    }
    if (mounted) {
      Navigator.pushReplacementNamed(context, '/manager');
    }
  }

  /// 稍后再说：不标记完成，下次登录还会回到这里。
  void _skip() {
    Navigator.pushReplacementNamed(context, '/manager');
  }

  /// 回车 / 「继续」按钮都走它。
  VoidCallback? get _primaryAction {
    if (_busy) {
      return null;
    }
    switch (_stage) {
      case _Stage.loading:
        return null;
      case _Stage.password:
        return _submitPassword;
      case _Stage.unlock:
        return _submitUnlock;
      case _Stage.dir:
        return _submitDir;
      case _Stage.dirs:
        return _submitDirs;
      case _Stage.scan:
        return _firstScan;
      case _Stage.done:
        return _finish;
    }
  }

  /// 会显示「第 n 步 / 共 m 步」的步骤；输密码/解锁属于入口，不算步骤。
  List<_Stage> get _numberedSteps => [
    if (!_hasPassword) _Stage.password,
    _Stage.dir,
    _Stage.dirs,
    _Stage.scan,
    _Stage.done,
  ];

  // --------------------------------------------------------------------------
  // 界面
  // --------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      body: Stack(
        children: [
          // 和登录页同款动态网格背景。
          const MoveGrid(),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 32,
                ),
                child: SizedBox(
                  width: 620,
                  child: CallbackShortcuts(
                    bindings: {
                      const SingleActivator(LogicalKeyboardKey.enter): () =>
                          _primaryAction?.call(),
                    },
                    child: Focus(focusNode: _primaryFocus, child: _card(l10n)),
                  ),
                ),
              ),
            ),
          ),
          MessageStack(),
        ],
      ),
    );
  }

  Widget _card(AppLocalizations l10n) {
    return Container(
      padding: const EdgeInsets.fromLTRB(28, 26, 28, 22),
      decoration: BoxDecoration(
        // 低透明度底板：网格背景会透出来，但文字仍然够对比。
        color: Colors.white.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _header(l10n),
          const SizedBox(height: 20),
          if (_stage == _Stage.loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else ...[
            _body(l10n),
            const SizedBox(height: 22),
            _actions(l10n),
          ],
        ],
      ),
    );
  }

  Widget _header(AppLocalizations l10n) {
    final steps = _numberedSteps;
    final index = steps.indexOf(_stage);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.setupTitle,
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: SettingsStyle.title,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          l10n.setupSubtitle,
          style: const TextStyle(
            fontSize: 12,
            height: 1.7,
            color: SettingsStyle.hint,
          ),
        ),
        if (index >= 0) ...[
          const SizedBox(height: 10),
          Text(
            l10n.setupStepCounter(index + 1, steps.length),
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: SettingsStyle.sectionTitle,
            ),
          ),
        ],
      ],
    );
  }

  Widget _body(AppLocalizations l10n) {
    switch (_stage) {
      case _Stage.loading:
        return const SizedBox.shrink();
      case _Stage.password:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.setupBootstrapTitle, style: _stepTitle),
            const SizedBox(height: 10),
            _warning(l10n.setupPasswordDefaultWarning),
            const SizedBox(height: 10),
            Text(l10n.setupBootstrapHint, style: _hint),
            const SizedBox(height: 14),
            _field(
              key: const ValueKey('setup-password'),
              controller: _newPassword,
              hint: l10n.setupPasswordNew,
              obscure: true,
              autofocus: true,
              // 第一个密码框回车先跳到「再输一次」，别直接提交。
              onSubmitted: _confirmFocus.requestFocus,
            ),
            const SizedBox(height: 10),
            _field(
              key: const ValueKey('setup-confirm-password'),
              controller: _confirmPassword,
              hint: l10n.setupPasswordConfirm,
              obscure: true,
              focusNode: _confirmFocus,
            ),
          ],
        );
      case _Stage.unlock:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.setupUnlockTitle, style: _stepTitle),
            const SizedBox(height: 10),
            Text(l10n.setupUnlockHint, style: _hint),
            const SizedBox(height: 14),
            _field(
              key: const ValueKey('setup-unlock-password'),
              controller: _currentPassword,
              hint: l10n.setupUnlockTitle,
              obscure: true,
              autofocus: true,
            ),
          ],
        );
      case _Stage.dir:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.setupDirSection, style: _stepTitle),
            const SizedBox(height: 10),
            Text(l10n.setupDirHint, style: _hint),
            const SizedBox(height: 14),
            _field(
              key: const ValueKey('setup-dir'),
              controller: _dir,
              hint: l10n.setupDirHint,
              autofocus: true,
            ),
          ],
        );
      case _Stage.dirs:
        return _dirsBody(l10n);
      case _Stage.scan:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.setupScanSection, style: _stepTitle),
            const SizedBox(height: 10),
            Text(l10n.setupScanHint, style: _hint),
          ],
        );
      case _Stage.done:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.setupDoneSection, style: _stepTitle),
            const SizedBox(height: 10),
            Text(l10n.setupDoneHint, style: _hint),
            if (_createdVersion != null) ...[
              const SizedBox(height: 8),
              Text(
                l10n.setupScanDone(_createdVersion!),
                style: const TextStyle(
                  fontSize: 11,
                  height: 1.6,
                  color: SettingsStyle.sectionTitle,
                ),
              ),
            ],
          ],
        );
    }
  }

  Widget _dirsBody(AppLocalizations l10n) {
    final covered = _info?.coveredDirs ?? const <String>[];
    final candidates = _candidates;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.setupDirsSection, style: _stepTitle),
        const SizedBox(height: 10),
        Text(l10n.setupDirsHint, style: _hint),
        if (covered.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            '${l10n.setupDirsCovered}: ${covered.join('、')}',
            style: const TextStyle(
              fontSize: 11,
              height: 1.6,
              color: SettingsStyle.sectionTitle,
            ),
          ),
        ],
        const SizedBox(height: 6),
        if (candidates == null || candidates.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(l10n.setupDirsEmpty, style: _hint),
          )
        else
          for (final entry in candidates.entries)
            // 卡片底板是 DecoratedBox，ListTile 需要自己的 Material 才能正常
            // 画水波纹（不然 debug 下会直接报断言）。
            Material(
              type: MaterialType.transparency,
              child: CheckboxListTile(
                key: ValueKey('setup-candidate-${entry.key}'),
                value: _selected.contains(entry.key),
                onChanged: covered.contains(entry.key)
                    ? null
                    : (checked) {
                        setState(() {
                          if (checked ?? false) {
                            _selected.add(entry.key);
                          } else {
                            _selected.remove(entry.key);
                          }
                        });
                      },
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(
                  entry.key,
                  style: const TextStyle(
                    fontSize: 13,
                    color: SettingsStyle.title,
                  ),
                ),
                subtitle: Text(
                  entry.value == SyncModes.must
                      ? l10n.syncModeMust
                      : l10n.syncModeOptional,
                  style: TextStyle(
                    fontSize: 11,
                    color: entry.value == SyncModes.must
                        ? SettingsStyle.sectionTitle
                        : SettingsStyle.hint,
                  ),
                ),
              ),
            ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            key: const ValueKey('setup-rescan'),
            onPressed: _busy ? null : () => _run(_scan),
            child: Text(
              l10n.setupDirsRescan,
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ),
      ],
    );
  }

  Widget _actions(AppLocalizations l10n) {
    final primary = _primaryAction;
    return Row(
      children: [
        TextButton(
          key: const ValueKey('setup-skip'),
          onPressed: _busy ? null : _skip,
          child: Text(
            l10n.setupSkip,
            style: const TextStyle(fontSize: 12, color: SettingsStyle.hint),
          ),
        ),
        const Spacer(),
        ElevatedButton(
          key: const ValueKey('setup-primary'),
          onPressed: primary,
          style: ElevatedButton.styleFrom(
            backgroundColor: PColors.primaryColor,
            foregroundColor: SettingsStyle.title,
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          ),
          child: Text(
            _primaryLabel(l10n),
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  String _primaryLabel(AppLocalizations l10n) {
    switch (_stage) {
      case _Stage.loading:
        return '';
      case _Stage.password:
        return l10n.setupBootstrapAction;
      case _Stage.unlock:
        return l10n.setupUnlockAction;
      case _Stage.dir:
        return l10n.setupContinue;
      case _Stage.dirs:
        return l10n.setupContinue;
      case _Stage.scan:
        return l10n.setupScanAction;
      case _Stage.done:
        return l10n.setupFinish;
    }
  }

  static const TextStyle _stepTitle = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    height: 1.4,
    color: SettingsStyle.title,
  );

  static const TextStyle _hint = TextStyle(
    fontSize: 11,
    height: 1.7,
    color: SettingsStyle.hint,
  );

  Widget _warning(String text) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: SettingsStyle.dangerBackground,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: SettingsStyle.dangerBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            size: 20,
            color: SettingsStyle.danger,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 11,
                height: 1.7,
                color: SettingsStyle.danger,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _field({
    required Key key,
    required TextEditingController controller,
    required String hint,
    bool obscure = false,
    bool autofocus = false,
    FocusNode? focusNode,
    VoidCallback? onSubmitted,
  }) {
    return TextField(
      key: key,
      controller: controller,
      focusNode: focusNode,
      obscureText: obscure,
      autofocus: autofocus,
      // 输入完直接回车 = 按「继续」。
      onSubmitted: (_) => (onSubmitted ?? _primaryAction)?.call(),
      style: const TextStyle(fontSize: 13),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(fontSize: 12, color: SettingsStyle.hint),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }
}

/// 服务端 `scan_covered_dirs` 返回的模式取值。
abstract final class SyncModes {
  static const String must = 'must';
  static const String optional = 'optional';
}
