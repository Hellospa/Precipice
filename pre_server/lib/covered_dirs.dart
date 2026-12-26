import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:share/share.dart';

/// 一眼就知道必须跟着同步的目录：不同步就进不去服或者少内容。
///
/// 只认名字（不区分大小写），命中就是 [SyncMode.must]。
const Set<String> essentialCoveredDirs = {
  'mods',
  'config',
  'defaultconfigs',
  'kubejs',
  'scripts',
  'datapacks',
  'tacz'
};

/// 扫描时直接跳过的目录：本机运行产物，或者根本不该整体同步的东西。
///
/// `saves` 是玩家自己的存档、`logs` / `crash-reports` / `screenshots` 是运行时
/// 产物，同步它们有害无益；`.cache` 之类的隐藏目录一律不看。
const Set<String> ignoredCoveredDirs = {
  'logs',
  'crash-reports',
  'screenshots',
  'saves',
  'backups',
  'debug',
  'natives',
  'downloads',
  '.cache',
};

/// 扫描 [minecraftDir] 下一层的目录，给出建议同步的目录和模式。
///
/// 返回「相对路径 -> 建议的 [SyncMode]」，只会出现 [SyncMode.must] 和
/// [SyncMode.optional]：认识的 modpack 目录算 `must`（不同步就跑不起来），
/// 其他存在的目录算 `optional`（由用户自己决定要不要同步）。
/// [ignoredCoveredDirs] 里的目录、隐藏目录和普通文件不会出现在结果里。
///
/// 只扫一层：`coveredDirs` 本来就是相对 [minecraftDir] 的子目录，UI 拿到这份
/// 建议后让用户勾选，再逐个 `add_covered_dir`。返回顺序按名字排序，同一份目录
/// 多次扫描结果稳定。
///
/// [minecraftDir] 不存在时抛 [FormatException]，由路由层转成 400。
Map<String, SyncMode> scanPossibleCoveredDirs(String minecraftDir) {
  final directory = Directory(minecraftDir);
  if (!directory.existsSync()) {
    throw FormatException('Minecraft 目录不存在：$minecraftDir');
  }

  final found = <String, SyncMode>{};
  for (final entity in directory.listSync(followLinks: false)) {
    if (entity is! Directory) {
      continue;
    }
    final name = p.basename(entity.path);
    final lower = name.toLowerCase();
    if (name.isEmpty ||
        name.startsWith('.') ||
        ignoredCoveredDirs.contains(lower)) {
      continue;
    }
    found[name] = essentialCoveredDirs.contains(lower)
        ? SyncMode.must
        : SyncMode.optional;
  }

  final names = found.keys.toList()..sort();
  return {for (final name in names) name: found[name]!};
}
