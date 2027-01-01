import 'package:flutter/material.dart';
import 'package:pre_ui/core/controllers/version_controller.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/manager/manager_side_panel.dart';
import 'package:pre_ui/manager/version_view.dart';
import 'package:pre_ui/utils/message_service.dart';
import 'package:pre_ui/utils/pcolors.dart';

/// 右侧版本面板：把版本树装进通用的 [ManagerSidePanel]。
class VersionPanel extends StatelessWidget {
  const VersionPanel({
    super.key,
    required this.controller,
    this.onVersionSelected,
  });

  final VersionController controller;

  /// 用户点选版本树节点时回调（版本 id）。
  final ValueChanged<String>? onVersionSelected;

  /// 右键菜单“设为运行版本”。
  Future<void> _setRunning(BuildContext context, String version) async {
    final l10n = AppLocalizations.of(context);
    final updated = await controller.setRunning(version);
    if (!updated || !context.mounted) {
      return;
    }
    MsgStackData().push(
      MessageType.info,
      l10n.versionSetRunningSuccess(controller.nameOf(version)),
    );
  }

  /// 右键菜单“删除此版本及后续版本”：先确认，再让服务端删整棵子树。
  Future<void> _deleteVersion(BuildContext context, String version) async {
    final l10n = AppLocalizations.of(context);
    final displayName = controller.nameOf(version);
    final subtree = collectVersionSubtree(controller.versions, version);
    if (subtree.isEmpty) {
      return;
    }
    final runningAffected = subtree.contains(controller.currentVersion);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        title: Text(
          l10n.versionDeleteTitle,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: PColors.darkTextColor,
          ),
        ),
        content: Text(
          [
            if (subtree.length == 1)
              l10n.versionDeleteMessageSingle(displayName)
            else
              l10n.versionDeleteMessage(displayName, subtree.length),
            if (runningAffected) l10n.versionDeleteRunningWarning,
          ].join('\n\n'),
          style: const TextStyle(fontSize: 12, color: PColors.darkTextColor),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              l10n.versionDeleteConfirm,
              style: const TextStyle(color: Color(0xFFC0565F)),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) {
      return;
    }

    final deleted = await controller.deleteVersionTree(version);
    if (deleted == null || !context.mounted) {
      return;
    }
    MsgStackData().push(
      MessageType.info,
      l10n.versionDeleteSuccess(deleted.length),
    );
  }

  /// 右键菜单“重命名”：只改显示名，版本 ID 与所有引用保持不变。
  Future<void> _renameVersion(BuildContext context, String version) async {
    final l10n = AppLocalizations.of(context);
    final currentName = controller.nameOf(version);
    final textController = TextEditingController(text: currentName);
    final newName = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        String? error;
        return StatefulBuilder(
          builder: (context, setState) {
            void submit() {
              final value = textController.text.trim();
              if (value.isEmpty || value.length > 80) {
                setState(() => error = l10n.versionRenameInvalid);
                return;
              }
              Navigator.of(dialogContext).pop(value);
            }

            return AlertDialog(
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              title: Text(
                l10n.versionRenameTitle,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: PColors.darkTextColor,
                ),
              ),
              content: TextField(
                controller: textController,
                autofocus: true,
                maxLength: 80,
                onSubmitted: (_) => submit(),
                decoration: InputDecoration(
                  labelText: l10n.versionRenameLabel,
                  errorText: error,
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: Text(
                    MaterialLocalizations.of(context).cancelButtonLabel,
                  ),
                ),
                TextButton(
                  onPressed: submit,
                  child: Text(l10n.versionRenameConfirm),
                ),
              ],
            );
          },
        );
      },
    );
    textController.dispose();
    if (newName == null || !context.mounted) {
      return;
    }
    final ok = await controller.renameVersion(version, newName);
    if (ok && context.mounted) {
      MsgStackData().push(MessageType.info, l10n.versionRenameSuccess(newName));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ManagerSidePanel(
      icon: Image.asset(
        'assets/images/manager/version-view.png',
        width: 24,
        height: 24,
      ),
      title: AppLocalizations.of(context).versionViewTitle,
      actions: [
        IconButton(
          icon: const Icon(Icons.refresh_rounded),
          onPressed: controller.refresh,
        ),
      ],
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          if (controller.loading && controller.versions.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }
          return VersionView(
            versions: controller.versions,
            selectedVersion: controller.selectedVersion,
            currentVersion: controller.currentVersion,
            onSelect: onVersionSelected,
            onSetRunning: (version) => _setRunning(context, version),
            onDeleteVersion: (version) => _deleteVersion(context, version),
            onRenameVersion: (version) => _renameVersion(context, version),
          );
        },
      ),
    );
  }
}
