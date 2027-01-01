import 'package:flutter/material.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/utils/pcolors.dart';
import 'package:pre_ui/utils/pwidgets.dart';
import 'package:share/share.dart';

/// 同步模式在 tile 上的圆点颜色。
Color syncModeDotColor(SyncMode syncMode) {
  return switch (syncMode) {
    SyncMode.must => const Color.fromARGB(255, 218, 122, 115),
    SyncMode.optional => const Color.fromARGB(255, 252, 208, 158),
    SyncMode.ignore => const Color.fromARGB(255, 166, 212, 214),
  };
}

/// 同步模式文字的颜色。
Color syncModeTextColor(SyncMode syncMode) {
  return switch (syncMode) {
    SyncMode.must => PColors.roseRed,
    SyncMode.optional => PColors.lightOrange,
    SyncMode.ignore => PColors.lightBlue,
  };
}

/// 同步模式的本地化名称。
String syncModeLabel(AppLocalizations l10n, SyncMode syncMode) {
  return switch (syncMode) {
    SyncMode.must => l10n.syncModeMust,
    SyncMode.optional => l10n.syncModeOptional,
    SyncMode.ignore => l10n.syncModeIgnore,
  };
}

/// 同步模式的说明文案。
String syncModeTip(AppLocalizations l10n, SyncMode syncMode) {
  return switch (syncMode) {
    SyncMode.must => l10n.syncModeMustTip,
    SyncMode.optional => l10n.syncModeOptionalTip,
    SyncMode.ignore => l10n.syncModeIgnoreTip,
  };
}

/// 给整块 tile 挂上右键手势。
///
/// [onSecondaryTap] 为空时不注册手势，事件继续冒泡给上层（例如列表滚动）。
class SecondaryTapRegion extends StatelessWidget {
  const SecondaryTapRegion({
    super.key,
    required this.onSecondaryTap,
    required this.child,
  });

  final void Function(Offset globalPosition)? onSecondaryTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final onSecondaryTap = this.onSecondaryTap;
    if (onSecondaryTap == null) {
      return child;
    }
    return GestureDetector(
      onSecondaryTapDown: (details) => onSecondaryTap(details.globalPosition),
      child: child,
    );
  }
}

class FileTile extends StatelessWidget {
  final String fileName;
  final SyncMode syncMode;
  final String? parentDir;

  /// 搜索结果的完整虚拟路径；普通目录列表里为 null。
  ///
  /// 非 null 时在文件名下面多显示一行「来自 <路径>」，tile 高度从 40 变成 48，
  /// 让跨目录搜索的结果一眼看出文件来自哪里。
  final String? sourcePath;
  final Function(String, SyncMode)? onSyncModeChanged;
  final void Function(Offset globalPosition)? onSecondaryTap;

  const FileTile({
    super.key,
    required this.fileName,
    required this.syncMode,
    this.parentDir,
    this.sourcePath,
    this.onSyncModeChanged,
    this.onSecondaryTap,
  });

  Widget _getSyncModeIcon(SyncMode syncMode, {double size = 10}) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: syncModeDotColor(syncMode),
      ),
    );
  }

  Widget _getSyncModeText(
    AppLocalizations l10n,
    SyncMode syncMode, {
    double fontSize = 10,
  }) {
    return Text(
      syncModeLabel(l10n, syncMode),
      style: TextStyle(
        fontSize: fontSize,
        color: syncModeTextColor(syncMode),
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
                    syncModeTip(l10n, syncMode),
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
    final originPath = sourcePath;
    final hasOrigin = originPath != null && originPath.isNotEmpty;
    return SecondaryTapRegion(
      onSecondaryTap: onSecondaryTap,
      child: Container(
        height: hasOrigin ? 48 : 40,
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
          padding: EdgeInsets.symmetric(
            horizontal: 8,
            vertical: hasOrigin ? 4 : 8,
          ),
          child: Row(
            spacing: 10,
            children: [
              Flexible(
                flex: 3,
                child: Row(
                  spacing: 10,
                  children: [
                    getFileTileIcon(),
                    Flexible(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            fileName,
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              fontFamily: 'FiraCode-Regular',
                            ),
                          ),
                          if (hasOrigin)
                            PrecipiceTooltip(
                              message: l10n.managerFileFromPath(originPath),
                              child: Text(
                                l10n.managerFileFromPath(originPath),
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 10,
                                  height: 1.25,
                                  fontWeight: FontWeight.normal,
                                  color: Color(0xFF5E737C),
                                  fontFamily: 'FiraCode-Regular',
                                ),
                              ),
                            ),
                        ],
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
      ),
    );
  }
}

class DirectoryTile extends StatefulWidget {
  final String directoryName;
  final void Function()? onTap;
  final void Function(Offset globalPosition)? onSecondaryTap;

  const DirectoryTile({
    super.key,
    required this.directoryName,
    this.onTap,
    this.onSecondaryTap,
  });

  @override
  _DirectoryTileState createState() => _DirectoryTileState();
}

class _DirectoryTileState extends State<DirectoryTile> {
  bool hover = false;

  @override
  Widget build(BuildContext context) {
    return SecondaryTapRegion(
      onSecondaryTap: widget.onSecondaryTap,
      child: Container(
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
                  width: 20,
                  height: 20,
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: InkWell(
                  onTap: widget.onTap,
                  onHover: (value) {
                    setState(() {
                      hover = value;
                    });
                  },
                  child: Text(
                    widget.directoryName,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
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
              ),
            ],
          ),
        ),
      ),
    );
  }
}
