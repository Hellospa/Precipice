import 'package:flutter/material.dart';
import 'package:pre_ui/core/controllers/buffer_controller.dart';
import 'package:pre_ui/core/controllers/file_browser_controller.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/utils/message_service.dart';
import 'package:pre_ui/utils/pcolors.dart';

/// 上传目标：先放进缓冲区（等发布）或直接写进版本（立即生效）。
enum UpdateTarget { buffer, version }

/// 选择上传目标并执行上传。
///
/// 上传由对话框自己发起：成功后关闭并弹一条提示；失败时控制器已经 push 过
/// 错误消息，对话框留在原地让用户重试。
///
/// 返回“上传至版本”时服务端新建的**版本名**（调用方要切过去并刷新版本树）；
/// 上传到缓冲区、没有任务或上传失败时返回 `null`。
Future<String?> showUpdateOptionDialog(
  BuildContext context, {
  required FileBrowserController controller,
  required BufferController bufferController,
}) {
  return showGeneralDialog<String>(
    context: context,
    // 上传中不允许点遮罩关掉：任务已经发出去了，界面却当成“取消”会更糟。
    barrierDismissible: false,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    transitionDuration: const Duration(milliseconds: 120),
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      return FadeTransition(opacity: animation, child: child);
    },
    pageBuilder: (context, animation, secondaryAnimation) {
      return UpdateOptionDialog(
        controller: controller,
        bufferController: bufferController,
      );
    },
  );
}

/// 上传方式选择框：缓冲区 / 版本。
class UpdateOptionDialog extends StatefulWidget {
  /// 创建一个上传方式选择框。
  const UpdateOptionDialog({
    super.key,
    required this.controller,
    required this.bufferController,
  });

  /// 上传动作的接收方（由 Manager 持有的文件浏览器控制器）。
  final FileBrowserController controller;

  /// 上传到缓冲区后用来刷新待发布数量（工具栏徽标）。
  final BufferController bufferController;

  @override
  State<UpdateOptionDialog> createState() => _UpdateOptionDialogState();
}

class _UpdateOptionDialogState extends State<UpdateOptionDialog> {
  /// 正在上传：两个选项和关闭按钮都禁用，避免重复提交。
  bool _busy = false;

  Future<void> _submit(UpdateTarget target) async {
    if (_busy) {
      return;
    }
    setState(() => _busy = true);

    final l10n = AppLocalizations.of(context);
    var submitted = false;
    String? newVersion;
    try {
      if (target == UpdateTarget.buffer) {
        submitted = await widget.controller.uploadToBuffer();
        if (submitted) {
          // 缓冲区里多了一批任务：先把待发布数量刷新出来，再关对话框。
          await widget.bufferController.refresh(
            widget.controller.currentVersion,
          );
        }
      } else {
        // 上传至版本会生成一个新版本，返回它的名字给调用方切换。
        newVersion = await widget.controller.upload();
        submitted = newVersion != null;
      }
    } catch (_) {
      // 具体错误已由 controller 统一弹提示，这里只恢复可点状态。
      if (mounted) {
        setState(() => _busy = false);
      }
      return;
    }

    if (!mounted) {
      return;
    }
    Navigator.of(context).pop(newVersion);
    if (!submitted) {
      return;
    }
    MsgStackData().push(
      MessageType.info,
      target == UpdateTarget.buffer
          ? l10n.updateToBufferSuccess
          : l10n.updateToVersionSuccess,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      constraints: const BoxConstraints(maxWidth: 400, maxHeight: 320),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 24,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    l10n.updateTitle,
                    style: const TextStyle(
                      color: PColors.darkTextColor,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: _busy ? null : () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              if (_busy) const LinearProgressIndicator(minHeight: 2),
              _optionButton(
                target: UpdateTarget.buffer,
                imagePath: 'assets/images/manager/update-buffer.png',
                color: PColors.roseRed,
                title: l10n.updateToBuffer,
                tip: l10n.updateToBufferTip,
              ),
              _optionButton(
                target: UpdateTarget.version,
                imagePath: 'assets/images/manager/update-version.png',
                color: PColors.lightGreen,
                title: l10n.updateToVersion,
                tip: l10n.updateToVersionTip,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 一个上传选项：图标 + 名称 + 说明。
  Widget _optionButton({
    required UpdateTarget target,
    required String imagePath,
    required Color color,
    required String title,
    required String tip,
  }) {
    return ElevatedButton(
      onPressed: _busy ? null : () => _submit(target),
      child: Row(
        spacing: 16,
        children: [
          Image.asset(imagePath, width: 28, height: 28, color: color),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(color: color)),
                Text(tip, style: TextStyle(fontSize: 12, color: color)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
