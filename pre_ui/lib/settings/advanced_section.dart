import 'dart:async';

import 'package:flutter/material.dart';
import 'package:pre_ui/core/api/advanced_repository.dart';
import 'package:pre_ui/core/api/api_exception.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/settings/settings_widgets.dart';
import 'package:pre_ui/utils/message_service.dart';
import 'package:pre_ui/utils/pcolors.dart';

/// 设置页的“高级”区域。
///
/// 默认被一层可点击的提示 overlay 盖住；点击后要求重新输入管理员密码，
/// 密码验证成功才向服务端换取 10 分钟有效的提权 token。离开设置页会立即锁定。
class AdvancedSection extends StatefulWidget {
  const AdvancedSection({super.key, this.active = true, this.repository});

  /// 设置页当前是否可见；从设置切走后自动收回高级权限。
  final bool active;

  /// 测试注入用；为空时使用真实仓库。
  final AdvancedRepository? repository;

  @override
  State<AdvancedSection> createState() => _AdvancedSectionState();
}

class _AdvancedSectionState extends State<AdvancedSection> {
  late final AdvancedRepository _repository =
      widget.repository ?? AdvancedRepository();

  bool _unlocked = false;
  bool _loading = false;
  bool _busy = false;
  String? _token;
  DateTime? _expiresAt;
  AdvancedInfo? _info;
  Timer? _expiryTimer;

  @override
  void didUpdateWidget(covariant AdvancedSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active && !widget.active) {
      _lock();
    }
  }

  @override
  void dispose() {
    _expiryTimer?.cancel();
    super.dispose();
  }

  void _scheduleExpiry() {
    _expiryTimer?.cancel();
    final expiresAt = _expiresAt;
    if (expiresAt == null) {
      return;
    }
    final remaining = expiresAt.difference(DateTime.now());
    if (remaining <= Duration.zero) {
      _lock();
      return;
    }
    _expiryTimer = Timer(remaining, () {
      if (!mounted) {
        return;
      }
      _lock();
      _showMessage(
        AppLocalizations.of(context).settingsAdvancedSessionExpired,
        MessageType.warn,
      );
    });
  }

  void _lock({bool notifyServer = true}) {
    final token = _token;
    _expiryTimer?.cancel();
    _expiryTimer = null;
    if (mounted) {
      setState(() {
        _unlocked = false;
        _loading = false;
        _busy = false;
        _token = null;
        _expiresAt = null;
        _info = null;
      });
    }
    if (notifyServer && token != null) {
      unawaited(
        _repository.lock(token).then<void>((_) {}, onError: (Object _) {}),
      );
    }
  }

  void _showMessage(String message, [MessageType type = MessageType.error]) {
    MsgStackData().push(type, message);
  }

  Future<void> _promptUnlock() async {
    final session = await showDialog<ElevationSession>(
      context: context,
      builder: (_) => _ElevationDialog(repository: _repository),
    );
    if (session == null || !mounted) {
      return;
    }

    setState(() {
      _unlocked = true;
      _loading = true;
      _token = session.token;
      _expiresAt = session.expiresAt;
      _info = null;
    });
    _scheduleExpiry();

    try {
      final info = await _repository.info(session.token);
      if (!mounted || _token != session.token) {
        return;
      }
      setState(() {
        _info = info;
        _loading = false;
      });
    } on ApiException catch (error) {
      if (!mounted || _token != session.token) {
        return;
      }
      _lock();
      _showMessage(_advancedErrorText(AppLocalizations.of(context), error));
    } catch (_) {
      if (!mounted || _token != session.token) {
        return;
      }
      _lock();
      _showMessage(AppLocalizations.of(context).settingsAdvancedFailed);
    }
  }

  Future<void> _editMinecraftDir() async {
    final info = _info;
    final token = _token;
    if (info == null || token == null || _busy) {
      return;
    }
    final l10n = AppLocalizations.of(context);
    final updated = await showDialog<String>(
      context: context,
      builder: (_) => _TextInputDialog(
        title: l10n.settingsAdvancedMinecraftDirDialogTitle,
        hint: l10n.settingsAdvancedMinecraftDirInputHint,
        initialValue: info.minecraftDir,
        actionLabel: l10n.settingsAdvancedSave,
        onSubmit: (value) => _repository.setMinecraftDir(token, value),
      ),
    );
    if (updated == null || !mounted || _token != token) {
      return;
    }
    setState(() {
      _info = (
        minecraftDir: updated,
        coveredDirs: info.coveredDirs,
        copyThreadCount: info.copyThreadCount,
        httpsEnabled: info.httpsEnabled,
        passwordIsDefault: info.passwordIsDefault,
        currentVersion: info.currentVersion,
      );
    });
    _showMessage(l10n.settingsAdvancedDirSaved, MessageType.info);
  }

  Future<void> _manageCoveredDirs() async {
    final info = _info;
    final token = _token;
    if (info == null || token == null || _busy) {
      return;
    }
    final updated = await showDialog<List<String>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CoveredDirsDialog(
        repository: _repository,
        token: token,
        initial: info.coveredDirs,
      ),
    );
    if (updated == null || !mounted || _token != token) {
      return;
    }
    setState(() {
      _info = (
        minecraftDir: info.minecraftDir,
        coveredDirs: updated,
        copyThreadCount: info.copyThreadCount,
        httpsEnabled: info.httpsEnabled,
        passwordIsDefault: info.passwordIsDefault,
        currentVersion: info.currentVersion,
      );
    });
  }

  Future<void> _confirmCopyFrom() async {
    final info = _info;
    final token = _token;
    if (info == null || token == null || _busy) {
      return;
    }
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        title: Text(
          l10n.settingsAdvancedCopyFromConfirmTitle,
          style: _dialogTitleStyle,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.settingsAdvancedCopyFromConfirmMessage(info.minecraftDir),
              style: _dialogContentStyle,
            ),
            const SizedBox(height: 8),
            Text(
              info.coveredDirs.isEmpty
                  ? l10n.settingsAdvancedEmptyDirs
                  : info.coveredDirs.join('、'),
              style: const TextStyle(
                fontFamily: 'FiraCode-Regular',
                fontSize: 11,
                color: SettingsStyle.hint,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(
              MaterialLocalizations.of(dialogContext).cancelButtonLabel,
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              l10n.settingsAdvancedRun,
              style: const TextStyle(color: SettingsStyle.danger),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }

    setState(() {
      _busy = true;
    });
    try {
      final result = await _repository.copyFrom(token);
      if (!mounted || _token != token) {
        return;
      }
      setState(() {
        _busy = false;
        if (result.created) {
          _info = (
            minecraftDir: info.minecraftDir,
            coveredDirs: info.coveredDirs,
            copyThreadCount: info.copyThreadCount,
            httpsEnabled: info.httpsEnabled,
            passwordIsDefault: info.passwordIsDefault,
            currentVersion: result.version,
          );
        }
      });
      _showMessage(
        result.created
            ? l10n.settingsAdvancedCopyFromDone(result.version)
            : l10n.settingsAdvancedCopyFromUnchanged,
        MessageType.info,
      );
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
      });
      if (error.code == ApiErrorCode.unauthorized) {
        _lock();
      }
      _showMessage(_advancedErrorText(l10n, error));
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
      });
      _showMessage(l10n.settingsAdvancedFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (!_unlocked) {
      return _buildLocked(l10n);
    }
    if (_loading || _info == null) {
      return SettingsCard(
        children: [
          SettingsRow(
            title: l10n.settingsAdvancedLoading,
            hint: l10n.settingsAdvancedSessionHint,
            trailing: const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        ],
      );
    }
    return _buildUnlocked(l10n, _info!);
  }

  Widget _buildLocked(AppLocalizations l10n) {
    return Stack(
      children: [
        IgnorePointer(
          child: SettingsCard(
            children: [
              SettingsRow(
                title: l10n.settingsAdvancedMinecraftDirTitle,
                hint: l10n.settingsAdvancedLockedValue,
                trailing: TextButton(
                  onPressed: null,
                  child: Text(l10n.settingsAdvancedEdit),
                ),
              ),
              SettingsRow(
                title: l10n.settingsAdvancedCoveredDirsTitle,
                hint: l10n.settingsAdvancedLockedValue,
                trailing: TextButton(
                  onPressed: null,
                  child: Text(l10n.settingsAdvancedManage),
                ),
              ),
              SettingsRow(
                title: l10n.settingsAdvancedRunCopyFromTitle,
                hint: l10n.settingsAdvancedRunCopyFromHint,
                trailing: TextButton(
                  onPressed: null,
                  child: Text(l10n.settingsAdvancedRun),
                ),
              ),
              SettingsRow(
                title: l10n.settingsAdvancedSessionTitle,
                hint: l10n.settingsAdvancedLockedValue,
                trailing: TextButton(
                  onPressed: null,
                  child: Text(l10n.settingsAdvancedLock),
                ),
              ),
            ],
          ),
        ),
        Positioned.fill(
          child: Material(
            color: Colors.white.withValues(alpha: 0.62),
            borderRadius: BorderRadius.circular(SettingsStyle.cardRadius),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _promptUnlock,
              mouseCursor: SystemMouseCursors.click,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.lock_outline_rounded,
                          size: 18,
                          color: SettingsStyle.danger,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        l10n.settingsAdvancedLockedTitle,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: SettingsStyle.title,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        l10n.settingsAdvancedLockedHint,
                        style: const TextStyle(
                          fontSize: 11,
                          color: SettingsStyle.hint,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildUnlocked(AppLocalizations l10n, AdvancedInfo info) {
    return SettingsCard(
      children: [
        SettingsRow(
          title: l10n.settingsAdvancedMinecraftDirTitle,
          hint: info.minecraftDir.isEmpty ? '—' : info.minecraftDir,
          trailing: _actionButton(
            l10n.settingsAdvancedEdit,
            _busy ? null : _editMinecraftDir,
          ),
        ),
        SettingsRow(
          title: l10n.settingsAdvancedCoveredDirsTitle,
          hint: info.coveredDirs.isEmpty
              ? l10n.settingsAdvancedEmptyDirs
              : info.coveredDirs.join('、'),
          trailing: _actionButton(
            l10n.settingsAdvancedManage,
            _busy ? null : _manageCoveredDirs,
          ),
        ),
        SettingsRow(
          title: l10n.settingsAdvancedRunCopyFromTitle,
          hint: l10n.settingsAdvancedRunCopyFromHint,
          trailing: _busy
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      l10n.settingsAdvancedRunning,
                      style: const TextStyle(
                        fontFamily: 'HarmonyOS_Sans',
                        fontSize: 11,
                        color: SettingsStyle.hint,
                      ),
                    ),
                  ],
                )
              : _actionButton(l10n.settingsAdvancedRun, _confirmCopyFrom),
        ),
        SettingsRow(
          title: l10n.settingsAdvancedSessionTitle,
          hint: l10n.settingsAdvancedSessionHint,
          trailing: _actionButton(l10n.settingsAdvancedLock, () => _lock()),
        ),
      ],
    );
  }
}

class _ElevationDialog extends StatefulWidget {
  const _ElevationDialog({required this.repository});

  final AdvancedRepository repository;

  @override
  State<_ElevationDialog> createState() => _ElevationDialogState();
}

class _ElevationDialogState extends State<_ElevationDialog> {
  final TextEditingController _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) {
      return;
    }
    final l10n = AppLocalizations.of(context);
    final password = _password.text;
    if (password.isEmpty) {
      setState(() {
        _error = l10n.settingsAdvancedWrongPassword;
      });
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final session = await widget.repository.reauth(password);
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(session);
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _error = error.code == ApiErrorCode.unauthorized
            ? l10n.settingsAdvancedWrongPassword
            : _advancedErrorText(l10n, error);
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _error = l10n.settingsAdvancedFailed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      title: Text(l10n.settingsAdvancedUnlockTitle, style: _dialogTitleStyle),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.settingsAdvancedUnlockMessage,
              style: _dialogContentStyle,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _password,
              autofocus: true,
              obscureText: true,
              enabled: !_busy,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: l10n.settingsAdvancedPasswordLabel,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: const TextStyle(
                  fontSize: 11,
                  color: SettingsStyle.danger,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        TextButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(l10n.settingsAdvancedUnlockAction),
        ),
      ],
    );
  }
}

class _CoveredDirsDialog extends StatefulWidget {
  const _CoveredDirsDialog({
    required this.repository,
    required this.token,
    required this.initial,
  });

  final AdvancedRepository repository;
  final String token;
  final List<String> initial;

  @override
  State<_CoveredDirsDialog> createState() => _CoveredDirsDialogState();
}

class _CoveredDirsDialogState extends State<_CoveredDirsDialog> {
  final TextEditingController _input = TextEditingController();
  late List<String> _dirs = [...widget.initial];
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    if (_busy) {
      return;
    }
    final value = _input.text.trim();
    if (value.isEmpty) {
      return;
    }
    final l10n = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final dirs = await widget.repository.addCoveredDir(widget.token, value);
      if (!mounted) {
        return;
      }
      setState(() {
        _dirs = dirs;
        _busy = false;
        _input.clear();
      });
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _error = _advancedErrorText(l10n, error);
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _error = l10n.settingsAdvancedFailed;
      });
    }
  }

  Future<void> _remove(String dir) async {
    if (_busy) {
      return;
    }
    final l10n = AppLocalizations.of(context);
    if (_dirs.length <= 1) {
      setState(() {
        _error = l10n.settingsAdvancedKeepOneDir;
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final dirs = await widget.repository.removeCoveredDir(widget.token, dir);
      if (!mounted) {
        return;
      }
      setState(() {
        _dirs = dirs;
        _busy = false;
      });
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _error = _advancedErrorText(l10n, error);
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _error = l10n.settingsAdvancedFailed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      title: Text(
        l10n.settingsAdvancedDirsDialogTitle,
        style: _dialogTitleStyle,
      ),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_dirs.isEmpty)
              Text(l10n.settingsAdvancedEmptyDirs, style: _dialogContentStyle)
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 180),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _dirs.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final dir = _dirs[index];
                    return Row(
                      children: [
                        const Icon(
                          Icons.folder_outlined,
                          size: 16,
                          color: SettingsStyle.sectionTitle,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            dir,
                            style: const TextStyle(
                              fontFamily: 'FiraCode-Regular',
                              fontSize: 12,
                              color: SettingsStyle.title,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: l10n.settingsAdvancedRemove,
                          onPressed: _busy ? null : () => _remove(dir),
                          icon: const Icon(Icons.delete_outline_rounded),
                          iconSize: 16,
                          color: SettingsStyle.danger,
                        ),
                      ],
                    );
                  },
                ),
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _input,
                    enabled: !_busy,
                    onSubmitted: (_) => _add(),
                    decoration: InputDecoration(
                      hintText: l10n.settingsAdvancedDirInputHint,
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: _busy ? null : _add,
                  child: Text(l10n.settingsAdvancedAdd),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: const TextStyle(
                  fontSize: 11,
                  color: SettingsStyle.danger,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(_dirs),
          child: Text(l10n.settingsAdvancedDone),
        ),
      ],
    );
  }
}

class _TextInputDialog extends StatefulWidget {
  const _TextInputDialog({
    required this.title,
    required this.hint,
    required this.initialValue,
    required this.actionLabel,
    required this.onSubmit,
  });

  final String title;
  final String hint;
  final String initialValue;
  final String actionLabel;
  final Future<String> Function(String value) onSubmit;

  @override
  State<_TextInputDialog> createState() => _TextInputDialogState();
}

class _TextInputDialogState extends State<_TextInputDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialValue,
  );
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) {
      return;
    }
    final value = _controller.text.trim();
    if (value.isEmpty) {
      return;
    }
    final l10n = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.onSubmit(value);
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(result);
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _error = _advancedErrorText(l10n, error);
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _error = l10n.settingsAdvancedFailed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      title: Text(widget.title, style: _dialogTitleStyle),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _controller,
              autofocus: true,
              enabled: !_busy,
              onSubmitted: (_) => _submit(),
              style: const TextStyle(
                fontFamily: 'FiraCode-Regular',
                fontSize: 12,
              ),
              decoration: InputDecoration(
                hintText: widget.hint,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: const TextStyle(
                  fontSize: 11,
                  color: SettingsStyle.danger,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        TextButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(widget.actionLabel),
        ),
      ],
    );
  }
}

Widget _actionButton(String label, VoidCallback? onPressed) {
  return TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      foregroundColor: PColors.darkTextColor,
      textStyle: const TextStyle(
        fontFamily: 'HarmonyOS_Sans',
        fontSize: 11,
        fontWeight: FontWeight.w600,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      minimumSize: const Size(0, 32),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
    child: Text(label),
  );
}

String _advancedErrorText(AppLocalizations l10n, ApiException error) {
  return switch (error.code) {
    ApiErrorCode.unauthorized => l10n.settingsAdvancedSessionExpired,
    ApiErrorCode.badRequest => l10n.settingsAdvancedInvalidInput,
    ApiErrorCode.notFound => l10n.settingsAdvancedNotFound,
    ApiErrorCode.timeout => l10n.settingsAdvancedTimeout,
    ApiErrorCode.network => l10n.settingsAdvancedNetworkError,
    _ => l10n.settingsAdvancedFailed,
  };
}

const TextStyle _dialogTitleStyle = TextStyle(
  fontSize: 16,
  fontWeight: FontWeight.bold,
  color: PColors.darkTextColor,
);

const TextStyle _dialogContentStyle = TextStyle(
  fontSize: 12,
  height: 1.5,
  color: PColors.darkTextColor,
);
