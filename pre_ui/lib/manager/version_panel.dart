import 'package:flutter/material.dart';
import 'package:pre_ui/core/controllers/version_controller.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/manager/version_view.dart';

/// 右侧版本列：标题、刷新按钮与版本树。
class VersionPanel extends StatelessWidget {
  const VersionPanel({
    super.key,
    required this.controller,
    this.onVersionSelected,
  });

  final VersionController controller;

  /// 用户点选版本树节点时回调（版本 id）。
  final ValueChanged<String>? onVersionSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white.withValues(alpha: 0.5),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Column(
          children: [
            Row(
              children: [
                Image.asset(
                  'assets/images/manager/version-view.png',
                  width: 24,
                  height: 24,
                ),
                Text(AppLocalizations.of(context).versionViewTitle),
                IconButton(
                  icon: const Icon(Icons.refresh_rounded),
                  onPressed: controller.refresh,
                ),
              ],
            ),
            Expanded(
              child: ListenableBuilder(
                listenable: controller,
                builder: (context, _) {
                  if (controller.loading && controller.versions.isEmpty) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  return VersionView(
                    versions: controller.versions,
                    selectedVersion: controller.selectedVersion,
                    onSelect: onVersionSelected,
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
