import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pre_ui/core/api/api_exception.dart';
import 'package:pre_ui/core/controllers/file_browser_controller.dart';
import 'package:pre_ui/core/settings/app_settings.dart';
import 'package:pre_ui/core/utils/virtual_path.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/manager/manager_side_panel.dart';
import 'package:pre_ui/utils/editor_typography.dart';
import 'package:pre_ui/utils/message_service.dart';
import 'package:pre_ui/utils/pcolors.dart';

enum _EditorStatus { loading, editable, binary, tooLarge, error }

/// 右侧的简易文本编辑器。
///
/// 读取打开时版本里的文件内容；保存只是把修改加入本地上传队列，
/// 由文件管理器里原有的「上传」流程生成新版本，和拖拽上传保持一致。
/// 二进制文件与服务端限制了大小的文件不展示文本框，只给提示。
class TextEditorPanel extends StatefulWidget {
  const TextEditorPanel({
    super.key,
    required this.path,
    required this.version,
    required this.controller,
    required this.onClose,
  });

  /// 版本内的虚拟路径（含文件名）。
  final String path;

  /// 打开编辑器时锁定的版本；切换版本时由 Manager 关闭编辑器。
  final String version;

  final FileBrowserController controller;

  /// 关闭编辑器，回到版本面板。
  final VoidCallback onClose;

  @override
  State<TextEditorPanel> createState() => _TextEditorPanelState();
}

class _TextEditorPanelState extends State<TextEditorPanel> {
  final TextEditingController _text = TextEditingController();

  _EditorStatus _status = _EditorStatus.loading;

  /// 上一次加载 / 保存时的内容，用来判断有没有未保存的修改。
  String _loadedText = '';
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _text.addListener(_onTextChanged);
    _load();
  }

  @override
  void dispose() {
    _text
      ..removeListener(_onTextChanged)
      ..dispose();
    super.dispose();
  }

  void _onTextChanged() {
    final dirty =
        _status == _EditorStatus.editable && _text.text != _loadedText;
    if (dirty != _dirty) {
      setState(() {
        _dirty = dirty;
      });
    }
  }

  Future<void> _load() async {
    try {
      final file = await widget.controller.readFile(
        widget.path,
        version: widget.version,
      );
      if (!mounted) {
        return;
      }
      if (file.binary) {
        setState(() {
          _status = _EditorStatus.binary;
        });
        return;
      }
      if (file.tooLarge) {
        setState(() {
          _status = _EditorStatus.tooLarge;
        });
        return;
      }
      _loadedText = file.content;
      _text.text = file.content;
      setState(() {
        _status = _EditorStatus.editable;
        _dirty = false;
      });
    } on ApiException {
      if (!mounted) {
        return;
      }
      setState(() {
        _status = _EditorStatus.error;
      });
    }
  }

  void _retry() {
    setState(() {
      _status = _EditorStatus.loading;
    });
    _load();
  }

  bool get _canSave => _status == _EditorStatus.editable && _dirty;

  void _save() {
    widget.controller.updateFileContent(
      widget.path,
      Uint8List.fromList(utf8.encode(_text.text)),
    );
    setState(() {
      _loadedText = _text.text;
      _dirty = false;
    });
    MsgStackData().push(
      MessageType.info,
      AppLocalizations.of(context).editorSaved,
    );
  }

  Future<void> _requestClose() async {
    if (!_dirty) {
      widget.onClose();
      return;
    }
    final l10n = AppLocalizations.of(context);
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        title: Text(
          l10n.editorUnsavedTitle,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: PColors.darkTextColor,
          ),
        ),
        content: Text(
          l10n.editorUnsavedMessage,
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
              l10n.editorDiscard,
              style: const TextStyle(color: PColors.roseRed),
            ),
          ),
        ],
      ),
    );
    if (discard == true && mounted) {
      widget.onClose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ManagerSidePanel(
      icon: const Icon(Icons.edit_note_rounded, size: 24),
      title: baseName(widget.path),
      actions: [
        IconButton(
          tooltip: l10n.editorSave,
          onPressed: _canSave ? _save : null,
          icon: const Icon(Icons.save_rounded),
        ),
        IconButton(
          tooltip: l10n.editorClose,
          onPressed: _requestClose,
          icon: const Icon(Icons.close_rounded),
        ),
      ],
      child: switch (_status) {
        _EditorStatus.loading => const Center(
          child: CircularProgressIndicator(),
        ),
        _EditorStatus.binary => _message(
          icon: Icons.data_object_rounded,
          title: l10n.editorBinaryMessage,
          hint: l10n.editorBinaryHint,
        ),
        _EditorStatus.tooLarge => _message(
          icon: Icons.file_present_rounded,
          title: l10n.editorTooLargeMessage,
        ),
        _EditorStatus.error => _message(
          icon: Icons.error_outline_rounded,
          title: l10n.editorLoadFailed,
          action: TextButton(onPressed: _retry, child: Text(l10n.editorRetry)),
        ),
        _EditorStatus.editable => ListenableBuilder(
          listenable: AppSettings.instance,
          builder: (context, _) => _buildEditor(),
        ),
      },
    );
  }

  Widget _buildEditor() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(8),
      child: TextField(
        controller: _text,
        expands: true,
        maxLines: null,
        minLines: null,
        keyboardType: TextInputType.multiline,
        textAlignVertical: TextAlignVertical.top,
        style: editorTextStyle(),
        decoration: const InputDecoration(
          border: InputBorder.none,
          isDense: true,
          contentPadding: EdgeInsets.zero,
        ),
      ),
    );
  }

  Widget _message({
    required IconData icon,
    required String title,
    String? hint,
    Widget? action,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 10,
          children: [
            Icon(icon, size: 40, color: PColors.brezze),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: PColors.darkTextColor,
              ),
            ),
            if (hint != null)
              Text(
                hint,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 11,
                  color: Color.fromARGB(197, 147, 163, 170),
                ),
              ),
            ?action,
          ],
        ),
      ),
    );
  }
}
