import 'package:flutter/material.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/utils/pcolors.dart';
import 'package:share/share.dart';

class FileTile extends StatelessWidget {
  final String fileName;
  final SyncMode syncMode;
  final String? parentDir;
  final Function(String, SyncMode)? onSyncModeChanged;

  const FileTile({
    super.key,
    required this.fileName,
    required this.syncMode,
    this.parentDir,
    this.onSyncModeChanged,
  });

  Widget _getSyncModeIcon(SyncMode syncMode, {double size = 10}) {
    Color backgroundColor = const Color.fromARGB(255, 218, 122, 115);
    switch (syncMode) {
      case SyncMode.optional:
        backgroundColor = const Color.fromARGB(255, 252, 208, 158);
        break;
      case SyncMode.ignore:
        backgroundColor = const Color.fromARGB(255, 166, 212, 214);
        break;
      default:
        break;
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, color: backgroundColor),
    );
  }

  Widget _getSyncModeText(
    AppLocalizations l10n,
    SyncMode syncMode, {
    double fontSize = 10,
  }) {
    Color textColor = PColors.roseRed;
    String modString = l10n.syncModeMust;
    switch (syncMode) {
      case SyncMode.optional:
        textColor = PColors.lightOrange;
        modString = l10n.syncModeOptional;
        break;
      case SyncMode.ignore:
        textColor = PColors.lightBlue;
        modString = l10n.syncModeIgnore;
        break;
      default:
        break;
    }
    return Text(
      modString,
      style: TextStyle(
        fontSize: fontSize,
        color: textColor,
        fontFamily: "FiraCode-Regular",
      ),
    );
  }

  Widget getSyncModeIcon(AppLocalizations l10n, SyncMode syncMode) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [_getSyncModeIcon(syncMode), _getSyncModeText(l10n, syncMode)],
    );
  }

  Widget buildChangeSyncModeOption(SyncMode syncMode, BuildContext context) {
    final l10n = AppLocalizations.of(context);
    String tipText = l10n.syncModeMustTip;
    switch (syncMode) {
      case SyncMode.optional:
        tipText = l10n.syncModeOptionalTip;
        break;
      case SyncMode.ignore:
        tipText = l10n.syncModeIgnoreTip;
        break;
      default:
        break;
    }

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () {
          onSyncModeChanged!(fileName, syncMode);
          Navigator.of(context).pop();
        },
        child: Row(
          spacing: 4,
          children: [
            _getSyncModeIcon(syncMode, size: 15),
            Flexible(
              child: Column(
                spacing: 2,
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _getSyncModeText(l10n, syncMode, fontSize: 12),
                  Text(
                    tipText,
                    style: TextStyle(fontSize: 10, color: Colors.grey),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget getFileTileIcon() {
    final extension = fileName.split('.').last.toLowerCase();
    Color backgroundColor = PColors.brezze;
    String imagePath = 'assets/images/manager/code-file.png';
    switch (extension) {
      case 'zip':
        if (parentDir != null) {
          backgroundColor = parentDir!.contains('shaderpacks')
              ? PColors.lavender
              : PColors.lightBlue;
          imagePath = parentDir!.contains('shaderpacks')
              ? 'assets/images/manager/shader-file.png'
              : 'assets/images/manager/zip-file.png';
        }
        break;
      case 'toml':
      case 'json':
        backgroundColor = PColors.lightGreen;
        imagePath = 'assets/images/manager/config-file.png';
        break;
      case 'jar':
        backgroundColor = PColors.lightOrange;
        imagePath = 'assets/images/manager/jar-file.png';
        break;
      default:
        break;
    }
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Image.asset(
          imagePath,
          color: Colors.white70,
          fit: BoxFit.fitHeight,
        ),
      ),
    );
  }

  void _showSyncModeChangeDialog(BuildContext context) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.attached) {
      return;
    }
    final origin = box.localToGlobal(Offset.zero);
    final buttonSize = box.size;
    const gap = 4.0;
    const dialogHeight = 130.0;
    final screenSize = MediaQuery.sizeOf(context);
    final placeAbove = origin.dy > dialogHeight + gap;

    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 120),
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        return FadeTransition(opacity: animation, child: child);
      },
      pageBuilder: (context, animation, secondaryAnimation) {
        return Stack(
          children: [
            Positioned(
              // 弹窗在按钮上方,右边缘与按钮右缘对齐;宽度自适应内容。
              right: screenSize.width - origin.dx - buttonSize.width - gap,
              bottom: placeAbove ? screenSize.height - origin.dy + gap : null,
              top: !placeAbove ? origin.dy + buttonSize.height + gap : null,
              child: IntrinsicWidth(
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black38,
                        blurRadius: 4,
                        spreadRadius: 0,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Column(
                      spacing: 4,
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        buildChangeSyncModeOption(SyncMode.must, context),
                        buildChangeSyncModeOption(SyncMode.optional, context),
                        buildChangeSyncModeOption(SyncMode.ignore, context),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          const BoxShadow(
            color: Colors.black38,
            blurRadius: 4,
            spreadRadius: 0,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          spacing: 10,
          children: [
            Flexible(
              flex: 3,
              child: Row(
                spacing: 10,
                children: [
                  getFileTileIcon(),
                  Text(
                    fileName,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'FiraCode-Regular',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              flex: 1,
              child: Builder(
                builder: (buttonContext) {
                  return MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () {
                        _showSyncModeChangeDialog(buttonContext);
                      },
                      child: getSyncModeIcon(l10n, syncMode),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class DirectoryTile extends StatefulWidget {
  final String directoryName;
  final void Function()? onTap;

  const DirectoryTile({super.key, required this.directoryName, this.onTap});

  @override
  _DirectoryTileState createState() => _DirectoryTileState();
}

class _DirectoryTileState extends State<DirectoryTile> {
  bool hover = false;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          const BoxShadow(
            color: Colors.black38,
            blurRadius: 4,
            spreadRadius: 0,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: PColors.lightOrange,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Image.asset(
                'assets/images/manager/folder.png',
                color: Colors.white70,
                width: 28,
                height: 28,
              ),
            ),
            const SizedBox(width: 10),
            InkWell(
              onTap: widget.onTap,
              onHover: (value) {
                setState(() {
                  hover = value;
                });
              },
              child: Text(
                widget.directoryName,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: hover ? Colors.blueAccent : Colors.black,
                  decoration: TextDecoration.underline,
                  fontFamily: "FiraCode-Regular",
                  decorationColor: hover
                      ? Colors.blueAccent
                      : Colors.transparent,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
