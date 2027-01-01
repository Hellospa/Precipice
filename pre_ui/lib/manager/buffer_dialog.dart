import 'package:flutter/material.dart';
import 'package:pre_ui/core/controllers/buffer_controller.dart';
import 'package:pre_ui/core/models/buffer_task.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/manager/file.dart';
import 'package:pre_ui/utils/message_service.dart';
import 'package:pre_ui/utils/pcolors.dart';

/// 操作名对应的强调色（比 PColors 的浅色更适合小号文字）。
const Color _addColor = Color(0xFF4C9A6A);
const Color _modifyColor = Color(0xFF4A87A6);
const Color _deleteColor = Color(0xFFC0565F);
const Color _renameColor = Color(0xFFB0823C);
const Color _modeColor = Color(0xFF5E7C8B);
const Color _subtleTextColor = Color(0xFF8A9AA3);

/// 打开缓冲区面板。
///
/// 返回值是发布成功时服务端新建的**版本名**：调用方要跟着切到新版本并刷新
/// 版本树；`null` 表示只是查看或丢弃，版本内容没有变化。
Future<String?> showBufferDialog(
  BuildContext context, {
  required BufferController buffer,
  required String version,
  String? versionName,
}) {
  return showGeneralDialog<String>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    transitionDuration: const Duration(milliseconds: 120),
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      return FadeTransition(opacity: animation, child: child);
    },
    pageBuilder: (context, animation, secondaryAnimation) {
      return BufferDialog(
        buffer: buffer,
        version: version,
        versionName: versionName,
      );
    },
  );
}

/// 缓冲区面板：列出当前版本还没发布的改动，可以发布到版本或丢弃。
class BufferDialog extends StatefulWidget {
  /// 创建一个缓冲区面板。
  const BufferDialog({
    super.key,
    required this.buffer,
    required this.version,
    this.versionName,
  });

  /// 缓冲区状态（由 Manager 持有，徽标和面板共用）。
  final BufferController buffer;

  /// 当前查看的版本，同时也是发布的目标版本。
  final String version;

  /// 当前版本的显示名；只用于文案，不参与任何请求。
  final String? versionName;

  @override
  State<BufferDialog> createState() => _BufferDialogState();
}

class _BufferDialogState extends State<BufferDialog> {
  @override
  void initState() {
    super.initState();
    // 徽标可能是旧的（别人刚上传过），打开面板时以服务端为准再拉一次。
    // 放到帧后执行，避免在 build 期间触发 ListenableBuilder 重建。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        widget.buffer.refresh(widget.version);
      }
    });
  }

  Future<void> _publish(AppLocalizations l10n) async {
    final buffer = widget.buffer;
    final confirmed = await _confirm(
      title: l10n.bufferPublishTitle,
      message: l10n.bufferPublishMessage(
        buffer.pending,
        widget.versionName ?? widget.version,
      ),
      action: l10n.bufferPublish,
      actionColor: _modeColor,
    );
    if (confirmed != true || !mounted) {
      return;
    }

    final ({int applied, String version, String name}) result;
    try {
      result = await buffer.publish();
    } catch (_) {
      // 具体错误已由 BufferController 统一弹提示，面板留在原地。
      return;
    }
    if (!mounted) {
      return;
    }
    MsgStackData().push(
      MessageType.info,
      l10n.bufferPublishSuccess(
        result.applied,
        result.name.isEmpty ? result.version : result.name,
      ),
    );
    Navigator.of(context).pop(result.version);
  }

  Future<void> _discard(AppLocalizations l10n) async {
    final buffer = widget.buffer;
    final discarded = buffer.pending;
    final confirmed = await _confirm(
      title: l10n.bufferDiscardTitle,
      message: l10n.bufferDiscardMessage(discarded),
      action: l10n.bufferDiscard,
      actionColor: _deleteColor,
    );
    if (confirmed != true || !mounted) {
      return;
    }

    final int count;
    try {
      count = await buffer.discard();
    } catch (_) {
      return;
    }
    if (!mounted) {
      return;
    }
    MsgStackData().push(MessageType.info, l10n.bufferDiscardSuccess(count));
    Navigator.of(context).pop();
  }

  Future<bool?> _confirm({
    required String title,
    required String message,
    required String action,
    required Color actionColor,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          title: Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: PColors.darkTextColor,
            ),
          ),
          content: Text(
            message,
            style: const TextStyle(fontSize: 12, color: PColors.darkTextColor),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(action, style: TextStyle(color: actionColor)),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      constraints: const BoxConstraints(maxWidth: 560, maxHeight: 460),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: ListenableBuilder(
          listenable: widget.buffer,
          builder: (context, _) {
            final buffer = widget.buffer;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _header(l10n, buffer),
                const SizedBox(height: 8),
                if (buffer.busy) ...[
                  const LinearProgressIndicator(minHeight: 2),
                  const SizedBox(height: 8),
                ],
                SizedBox(height: 240, child: _content(l10n, buffer)),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: _actions(l10n, buffer),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// 标题行：缓冲区、版本号、待发布数量与关闭按钮。
  Widget _header(AppLocalizations l10n, BufferController buffer) {
    return Row(
      children: [
        const Icon(Icons.inbox_rounded, size: 22, color: PColors.primaryColor),
        const SizedBox(width: 8),
        Text(
          l10n.bufferTitle,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: PColors.darkTextColor,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            l10n.bufferVersion(widget.versionName ?? widget.version),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: _subtleTextColor),
          ),
        ),
        if (!buffer.loading && buffer.hasPending)
          Text(
            l10n.bufferPendingCount(buffer.pending),
            style: const TextStyle(fontSize: 12, color: _modeColor),
          ),
        IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: buffer.busy ? null : () => Navigator.of(context).pop(),
        ),
      ],
    );
  }

  /// 面板主体：加载中 / 空 / 任务列表。
  Widget _content(AppLocalizations l10n, BufferController buffer) {
    if (buffer.loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (!buffer.hasPending) {
      return Center(
        child: Text(
          l10n.bufferEmpty,
          style: const TextStyle(fontSize: 12, color: _subtleTextColor),
        ),
      );
    }
    return ListView.separated(
      padding: EdgeInsets.zero,
      itemCount: buffer.tasks.length,
      separatorBuilder: (context, index) =>
          const Divider(height: 1, color: Color(0x1F000000)),
      itemBuilder: (context, index) => _taskTile(l10n, buffer.tasks[index]),
    );
  }

  /// 一条待发布改动：图标 + 路径（可带说明）+ 操作名。
  Widget _taskTile(AppLocalizations l10n, BufferTask task) {
    final style = _styleOf(l10n, task);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      child: Row(
        children: [
          Icon(style.icon, size: 18, color: style.color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  task.path,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: PColors.darkTextColor,
                  ),
                ),
                if (style.detail != null)
                  Text(
                    style.detail!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: _subtleTextColor,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            style.label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: style.color,
            ),
          ),
        ],
      ),
    );
  }

  /// 底部按钮：有改动时是「丢弃 + 发布」，没有改动时只有「关闭」。
  List<Widget> _actions(AppLocalizations l10n, BufferController buffer) {
    // 加载中/正在发布时按钮不可点，避免拿着旧列表做决定。
    final disabled = buffer.busy || buffer.loading;
    if (!buffer.hasPending) {
      return [
        TextButton(
          onPressed: disabled ? null : () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).closeButtonLabel),
        ),
      ];
    }
    return [
      TextButton(
        onPressed: disabled ? null : () => _discard(l10n),
        child: Text(
          l10n.bufferDiscard,
          style: const TextStyle(color: _deleteColor),
        ),
      ),
      const SizedBox(width: 8),
      FilledButton(
        onPressed: disabled ? null : () => _publish(l10n),
        child: buffer.busy
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Text(l10n.bufferPublish),
      ),
    ];
  }

  /// 任务类型 -> 展示样式。
  ({IconData icon, Color color, String label, String? detail}) _styleOf(
    AppLocalizations l10n,
    BufferTask task,
  ) {
    switch (task.operation) {
      case 'add':
      case 'addByHash':
        return (
          icon: Icons.add_circle_outline_rounded,
          color: _addColor,
          label: l10n.bufferOperationAdd,
          detail: null,
        );
      case 'modify':
      case 'modifyByHash':
        return (
          icon: Icons.edit_outlined,
          color: _modifyColor,
          label: l10n.bufferOperationModify,
          detail: null,
        );
      case 'delete':
        return (
          icon: Icons.delete_outline_rounded,
          color: _deleteColor,
          label: l10n.bufferOperationDelete,
          detail: null,
        );
      case 'rename':
        return (
          icon: Icons.drive_file_rename_outline_rounded,
          color: _renameColor,
          label: l10n.bufferOperationRename,
          detail: task.name == null ? null : '→ ${task.name}',
        );
      case 'changeSyncMode':
        return (
          icon: Icons.tune_rounded,
          color: _modeColor,
          label: l10n.bufferOperationChangeSyncMode,
          detail: task.syncMode == null
              ? null
              : syncModeLabel(l10n, task.syncMode!),
        );
      default:
        return (
          icon: Icons.help_outline_rounded,
          color: _subtleTextColor,
          label: task.operation,
          detail: null,
        );
    }
  }
}
