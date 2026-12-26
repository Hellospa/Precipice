import 'package:flutter/material.dart';
import 'package:pre_ui/core/i18n/app_language.dart';
import 'package:pre_ui/core/i18n/locale_controller.dart';
import 'package:pre_ui/core/settings/app_settings.dart';
import 'package:pre_ui/core/storage/session_store.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/settings/advanced_section.dart';
import 'package:pre_ui/settings/settings_widgets.dart';
import 'package:pre_ui/utils/editor_typography.dart';
import 'package:pre_ui/utils/message_service.dart';
import 'package:pre_ui/utils/pcolors.dart';

/// 设置页：本机偏好，修改后立即生效。
///
/// 目前只放已经能真正生效的几项：语言、编辑器字号/行高、退出登录和重置。
/// 上传默认值、删除确认等还没接线的项，等真正接上行为后再加进来。
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, this.active = true});

  /// AppShell 当前是否停在设置页；切走后高级权限会自动收回。
  final bool active;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Material(
      color: Colors.transparent,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: SettingsStyle.surface,
            borderRadius: BorderRadius.circular(SettingsStyle.cardRadius),
            border: Border.all(color: SettingsStyle.surfaceBorder, width: 2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final horizontal = constraints.maxWidth < 720 ? 16.0 : 32.0;
              return SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(horizontal, 28, horizontal, 40),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 840),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const _PageHeader(),
                        const SizedBox(height: 28),
                        SettingsSection(
                          title: l10n.settingsGeneralSection,
                          child: const SettingsCard(children: [_LanguageRow()]),
                        ),
                        const SizedBox(height: 24),
                        SettingsSection(
                          title: l10n.settingsEditorSection,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: const [
                              SettingsCard(
                                children: [
                                  _EditorFontSizeRow(),
                                  _EditorFontWeightRow(),
                                  _EditorLineHeightRow(),
                                  _EditorLineCountRow(),
                                ],
                              ),
                              SizedBox(height: 10),
                              _EditorPreview(),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),
                        SettingsSection(
                          title: l10n.settingsAccountSection,
                          child: const SettingsCard(children: [_LogoutRow()]),
                        ),
                        const SizedBox(height: 24),
                        SettingsSection(
                          title: l10n.settingsAdvancedSection,
                          child: AdvancedSection(active: active),
                        ),
                        const SizedBox(height: 24),
                        SettingsSection(
                          title: l10n.settingsDangerSection,
                          danger: true,
                          child: const SettingsCard(
                            danger: true,
                            children: [_ResetRow()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _PageHeader extends StatelessWidget {
  const _PageHeader();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.settingsTitle,
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            height: 1.2,
            color: PColors.darkTextColor,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          l10n.settingsSubtitle,
          style: const TextStyle(
            fontSize: 12,
            height: 1.6,
            color: SettingsStyle.hint,
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 通用
// ---------------------------------------------------------------------------

class _LanguageRow extends StatelessWidget {
  const _LanguageRow();

  /// “跟随系统”不是一种 AppLanguage，用这个哨兵值表示 null。
  static const String _systemId = 'system';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: LocaleController.instance,
      builder: (context, _) {
        final locale = LocaleController.instance.value;
        final selected = locale == null
            ? _systemId
            : AppLanguages.byLocale(locale)?.id ?? _systemId;
        // 显式选过语言就直接用；跟随系统时看 MaterialApp 解析后的 locale。
        final resolved = locale != null
            ? AppLanguages.byLocale(locale)
            : AppLanguages.byLocale(Localizations.localeOf(context));

        return SettingsRow(
          title: l10n.settingsLanguageTitle,
          hint: l10n.settingsLanguageHint(
            resolved?.displayName ?? AppLanguages.fallback.displayName,
          ),
          trailing: SegmentedButton<String>(
            segments: [
              ButtonSegment(
                value: _systemId,
                label: Text(l10n.settingsLanguageSystem),
              ),
              for (final language in AppLanguages.supported)
                ButtonSegment(
                  value: language.id,
                  label: Text(language.displayName),
                ),
            ],
            selected: {selected},
            onSelectionChanged: (selection) => _select(selection.first),
            showSelectedIcon: false,
            style: _segmentedStyle(),
          ),
        );
      },
    );
  }

  void _select(String id) {
    if (id == _systemId) {
      LocaleController.instance.followSystem();
      return;
    }
    final language = AppLanguages.byId(id);
    if (language != null) {
      LocaleController.instance.setLanguage(language);
    }
  }
}

// ---------------------------------------------------------------------------
// 编辑器
// ---------------------------------------------------------------------------

class _EditorFontSizeRow extends StatelessWidget {
  const _EditorFontSizeRow();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: AppSettings.instance,
      builder: (context, _) {
        final size = AppSettings.instance.editorFontSize;
        return SettingsRow(
          title: l10n.settingsEditorFontSizeTitle,
          hint: l10n.settingsEditorFontSizeHint,
          trailing: _NumberStepper(
            value: '$size',
            decreaseTooltip: l10n.settingsFontSizeDecrease,
            increaseTooltip: l10n.settingsFontSizeIncrease,
            onDecrease: size > AppSettings.minEditorFontSize
                ? () => AppSettings.instance.setEditorFontSize(size - 1)
                : null,
            onIncrease: size < AppSettings.maxEditorFontSize
                ? () => AppSettings.instance.setEditorFontSize(size + 1)
                : null,
          ),
        );
      },
    );
  }
}

class _EditorLineHeightRow extends StatelessWidget {
  const _EditorLineHeightRow();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: AppSettings.instance,
      builder: (context, _) {
        return SettingsRow(
          title: l10n.settingsEditorLineHeightTitle,
          hint: l10n.settingsEditorLineHeightHint,
          trailing: SegmentedButton<double>(
            segments: [
              for (final height in AppSettings.editorLineHeights)
                ButtonSegment(
                  value: height,
                  label: Text(height.toStringAsFixed(1)),
                ),
            ],
            selected: {AppSettings.instance.editorLineHeight},
            onSelectionChanged: (selection) =>
                AppSettings.instance.setEditorLineHeight(selection.first),
            showSelectedIcon: false,
            style: _segmentedStyle(),
          ),
        );
      },
    );
  }
}

class _EditorFontWeightRow extends StatelessWidget {
  const _EditorFontWeightRow();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: AppSettings.instance,
      builder: (context, _) {
        return SettingsRow(
          title: l10n.settingsEditorFontWeightTitle,
          hint: l10n.settingsEditorFontWeightHint,
          trailing: SegmentedButton<FontWeight>(
            segments: [
              for (final weight in AppSettings.editorFontWeights)
                ButtonSegment(
                  value: weight,
                  label: Text(_fontWeightLabel(l10n, weight)),
                ),
            ],
            selected: {AppSettings.instance.editorFontWeight},
            onSelectionChanged: (selection) =>
                AppSettings.instance.setEditorFontWeight(selection.first),
            showSelectedIcon: false,
            style: _segmentedStyle(),
          ),
        );
      },
    );
  }

  static String _fontWeightLabel(AppLocalizations l10n, FontWeight weight) {
    return switch (weight.value) {
      700 => l10n.settingsEditorFontWeightBold,
      _ => l10n.settingsEditorFontWeightRegular,
    };
  }
}

class _EditorLineCountRow extends StatelessWidget {
  const _EditorLineCountRow();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: AppSettings.instance,
      builder: (context, _) {
        return SettingsRow(
          title: l10n.settingsEditorLineCountTitle,
          hint: l10n.settingsEditorLineCountHint,
          trailing: Switch(
            value: AppSettings.instance.editorLineCountEnabled,
            onChanged: (value) =>
                AppSettings.instance.setEditorLineCountEnabled(value),
          ),
        );
      },
    );
  }
}

/// 字号步进器。精确值用 +/− 比滑块更好点，也方便键盘操作。
class _NumberStepper extends StatelessWidget {
  const _NumberStepper({
    required this.value,
    required this.decreaseTooltip,
    required this.increaseTooltip,
    this.onDecrease,
    this.onIncrease,
  });

  final String value;
  final String decreaseTooltip;
  final String increaseTooltip;
  final VoidCallback? onDecrease;
  final VoidCallback? onIncrease;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 32,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: PColors.brezze.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _StepperButton(
            icon: Icons.remove_rounded,
            tooltip: decreaseTooltip,
            onPressed: onDecrease,
          ),
          SizedBox(
            width: 42,
            child: Text(
              value,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'FiraCode-Regular',
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: PColors.darkTextColor,
              ),
            ),
          ),
          _StepperButton(
            icon: Icons.add_rounded,
            tooltip: increaseTooltip,
            onPressed: onIncrease,
          ),
        ],
      ),
    );
  }
}

class _StepperButton extends StatelessWidget {
  const _StepperButton({
    required this.icon,
    required this.tooltip,
    this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 400),
      child: IconButton(
        onPressed: onPressed,
        icon: Icon(icon, size: 14),
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 30, height: 30),
        visualDensity: VisualDensity.compact,
        style: IconButton.styleFrom(
          foregroundColor: PColors.darkTextColor,
          disabledForegroundColor: PColors.brezze,
        ),
      ),
    );
  }
}

/// 编辑器预览：和右侧编辑器共用 [editorTextStyle]，改字号/行高时立即变化。
class _EditorPreview extends StatelessWidget {
  const _EditorPreview();

  static const String _sample = '''
public class ModPack {
    void sync() {
        return;
    }
}''';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.58),
        borderRadius: BorderRadius.circular(SettingsStyle.cardRadius),
        border: Border.all(color: Colors.white, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.settingsEditorPreview,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: Color(0xFF8A9AA1),
            ),
          ),
          const SizedBox(height: 8),
          ListenableBuilder(
            listenable: AppSettings.instance,
            builder: (context, _) => _buildSample(),
          ),
        ],
      ),
    );
  }

  /// 和右侧编辑器一样：开启行号时在正文左侧画一列行号。
  Widget _buildSample() {
    final text = Text(_sample, style: editorTextStyle());
    if (!AppSettings.instance.editorLineCountEnabled) {
      return text;
    }

    final numbers = [
      for (var i = 1; i <= _sample.split('\n').length; i++) '$i',
    ].join('\n');
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          key: const Key('settings-editor-line-numbers'),
          padding: const EdgeInsets.only(right: 8),
          decoration: BoxDecoration(
            color: const Color(0xFFF7FAFB),
            border: Border(
              right: BorderSide(color: PColors.brezze.withValues(alpha: 0.35)),
            ),
          ),
          child: Text(
            numbers,
            textAlign: TextAlign.right,
            style: editorLineNumberStyle(),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(child: text),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 账户 / 危险操作
// ---------------------------------------------------------------------------

class _LogoutRow extends StatelessWidget {
  const _LogoutRow();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SettingsRow(
      title: l10n.settingsLogoutTitle,
      hint: l10n.settingsLogoutHint,
      trailing: TextButton(
        onPressed: () => _confirmLogout(context),
        style: TextButton.styleFrom(
          foregroundColor: SettingsStyle.danger,
          textStyle: const TextStyle(
            fontFamily: 'HarmonyOS_Sans',
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          minimumSize: const Size(0, 32),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: Text(l10n.settingsLogoutConfirm),
      ),
    );
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        title: Text(l10n.settingsLogoutConfirmTitle, style: _dialogTitleStyle),
        content: Text(
          l10n.settingsLogoutConfirmMessage,
          style: _dialogContentStyle,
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
              l10n.settingsLogoutConfirm,
              style: const TextStyle(color: SettingsStyle.danger),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) {
      return;
    }

    await SessionStore.instance.clearToken();
    if (!context.mounted) {
      return;
    }
    Navigator.of(context).pushNamedAndRemoveUntil('/login', (route) => false);
  }
}

class _ResetRow extends StatelessWidget {
  const _ResetRow();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SettingsRow(
      title: l10n.settingsResetTitle,
      hint: l10n.settingsResetHint,
      trailing: OutlinedButton(
        onPressed: () => _confirmReset(context),
        style: OutlinedButton.styleFrom(
          foregroundColor: SettingsStyle.danger,
          side: BorderSide(color: SettingsStyle.danger.withValues(alpha: 0.55)),
          textStyle: const TextStyle(
            fontFamily: 'HarmonyOS_Sans',
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          minimumSize: const Size(0, 32),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        child: Text(l10n.settingsResetConfirm),
      ),
    );
  }

  Future<void> _confirmReset(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        title: Text(l10n.settingsResetConfirmTitle, style: _dialogTitleStyle),
        content: Text(
          l10n.settingsResetConfirmMessage,
          style: _dialogContentStyle,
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
              l10n.settingsResetConfirm,
              style: const TextStyle(color: SettingsStyle.danger),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) {
      return;
    }

    await AppSettings.instance.resetAll();
    if (!context.mounted) {
      return;
    }
    MsgStackData().push(
      MessageType.info,
      AppLocalizations.of(context).settingsResetDone,
    );
  }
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

ButtonStyle _segmentedStyle() {
  return SegmentedButton.styleFrom(
    backgroundColor: Colors.white,
    foregroundColor: PColors.darkTextColor,
    selectedBackgroundColor: SettingsStyle.selectedBackground,
    selectedForegroundColor: PColors.darkTextColor,
    side: BorderSide(color: PColors.brezze.withValues(alpha: 0.45)),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    textStyle: const TextStyle(
      fontFamily: 'HarmonyOS_Sans',
      fontSize: 11,
      fontWeight: FontWeight.w600,
    ),
    padding: const EdgeInsets.symmetric(horizontal: 10),
    visualDensity: VisualDensity.compact,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    minimumSize: const Size(0, 30),
  );
}
