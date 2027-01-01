import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pre_ui/core/api/file_repository.dart';
import 'package:pre_ui/core/controllers/buffer_controller.dart';
import 'package:pre_ui/core/controllers/file_browser_controller.dart';
import 'package:pre_ui/core/models/buffer_task.dart';
import 'package:pre_ui/core/models/element_data.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/manager/file.dart';
import 'package:pre_ui/manager/file_manager.dart';
import 'package:pre_ui/utils/pcolors.dart';
import 'package:share/share.dart';

/// 版本里的全部文件：根目录、mods、mods/sub 和 config 都有命中 jei 的文件。
const _allFiles = <(String, SyncMode)>[
  ('jei-1.21.1.jar', SyncMode.must),
  ('tacz-1.21.1.jar', SyncMode.optional),
  ('mods/jei-1.21.1-19.21.0.247.jar', SyncMode.must),
  ('mods/sub/jei-addon.jar', SyncMode.optional),
  ('config/jei.toml', SyncMode.must),
];

class _FakeFileRepository extends FileRepository {
  final List<(String, String, FileSearchScope)> searchCalls = [];

  @override
  Future<List<ElementData>> list({
    required String path,
    String? version,
  }) async {
    if (path == 'mods') {
      return const [
        ElementData(name: 'sub', syncMode: SyncMode.must, isDirectory: true),
        ElementData(
          name: 'jei-1.21.1-19.21.0.247.jar',
          syncMode: SyncMode.must,
          isDirectory: false,
        ),
      ];
    }
    return const [
      ElementData(name: 'mods', syncMode: SyncMode.must, isDirectory: true),
      ElementData(
        name: 'jei-1.21.1.jar',
        syncMode: SyncMode.must,
        isDirectory: false,
      ),
      ElementData(
        name: 'tacz-1.21.1.jar',
        syncMode: SyncMode.optional,
        isDirectory: false,
      ),
    ];
  }

  @override
  Future<List<ElementData>> search({
    required String path,
    required String query,
    required FileSearchScope scope,
    String? version,
  }) async {
    searchCalls.add((path, query, scope));
    final needle = query.toLowerCase();
    final prefix = path.isEmpty ? '' : '$path/';
    return [
      for (final (filePath, mode) in _allFiles)
        if (_inScope(filePath, prefix, scope) &&
            filePath.split('/').last.toLowerCase().contains(needle))
          ElementData(
            name: filePath.split('/').last,
            path: filePath,
            syncMode: mode,
            isDirectory: false,
          ),
    ];
  }

  bool _inScope(String filePath, String prefix, FileSearchScope scope) {
    switch (scope) {
      case FileSearchScope.global:
        return true;
      case FileSearchScope.current:
        return filePath.startsWith(prefix) &&
            !filePath.substring(prefix.length).contains('/');
      case FileSearchScope.subtree:
        return filePath.startsWith(prefix);
    }
  }
}

class _FakeBufferRepository extends FileRepository {
  @override
  Future<List<BufferTask>> listBuffer({String? version}) async => const [];
}

BoxDecoration _fieldDecoration(WidgetTester tester) {
  final field = tester.widget<AnimatedContainer>(
    find.byKey(const ValueKey('manager-search-field')),
  );
  return field.decoration! as BoxDecoration;
}

Color? _tagBackground(WidgetTester tester, String scopeName) {
  final box = tester.widget<AnimatedContainer>(
    find.descendant(
      of: find.byKey(ValueKey('manager-search-scope-$scopeName')),
      matching: find.byType(AnimatedContainer),
    ),
  );
  return (box.decoration! as BoxDecoration).color;
}

/// 新加的提示必须沿用工具栏 Tooltip 的白底圆角 + 加粗蓝灰小字样式。
void _expectUnifiedTooltipStyle(Tooltip tooltip) {
  final decoration = tooltip.decoration! as BoxDecoration;
  expect(decoration.color, Colors.white70);
  expect(decoration.borderRadius, BorderRadius.circular(8));
  expect(
    tooltip.textStyle,
    const TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w700,
      color: Color.fromARGB(197, 96, 125, 139),
    ),
  );
  expect(tooltip.waitDuration, const Duration(milliseconds: 400));
  expect(tooltip.preferBelow, isTrue);
  expect(tooltip.verticalOffset, 10);
}

void main() {
  testWidgets('搜索框是圆角填充、无下划线；标签切换全局/本层/下层并显示来源路径', (tester) async {
    tester.view.physicalSize = const Size(1000, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repository = _FakeFileRepository();
    final browser = FileBrowserController(repository: repository);
    final buffer = BufferController(repository: _FakeBufferRepository());
    addTearDown(browser.dispose);
    addTearDown(buffer.dispose);
    browser.restoreVersion('v1');
    await browser.reload();
    String? editedPath;

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: FileManager(
            controller: browser,
            bufferController: buffer,
            onEditFile: (path) => editedPath = path,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 圆角填充在输入框外层，输入本体完全无边框、无下划线。
    expect(
      _fieldDecoration(tester).color,
      PColors.primaryColor.withValues(alpha: 0.3),
    );
    expect(_fieldDecoration(tester).borderRadius, BorderRadius.circular(6));
    final fieldDecoration = tester
        .widget<TextField>(find.byType(TextField))
        .decoration!;
    expect(fieldDecoration.border, InputBorder.none);
    expect(fieldDecoration.focusedBorder, InputBorder.none);
    expect(fieldDecoration.filled, isNot(true));
    expect(fieldDecoration.hintText, '输入目录路径');
    expect(
      find.byKey(const ValueKey('manager-search-scope-global')),
      findsNothing,
    );

    // 聚焦时整个外壳亮起 1.5px 描边，和是否有文字无关。
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(
      _fieldDecoration(tester).border!.top,
      const BorderSide(color: Color(0xFF6E98AD), width: 1.5),
    );

    // 进入搜索模式：出现三个 GitHub label 风格的标签，默认选中「本层」。
    browser.changeMode(1);
    await tester.pumpAndSettle();
    expect(find.text('全局'), findsOneWidget);
    expect(find.text('本层'), findsOneWidget);
    expect(find.text('下层'), findsOneWidget);
    expect(_tagBackground(tester, 'current'), const Color(0xFFD5E3E9));
    expect(_tagBackground(tester, 'global'), Colors.transparent);
    final scopeTooltip = tester.widget<Tooltip>(
      find.descendant(
        of: find.byKey(const ValueKey('manager-search-scope-global')),
        matching: find.byType(Tooltip),
      ),
    );
    expect(scopeTooltip.message, '搜索当前版本的整个目录树');
    _expectUnifiedTooltipStyle(scopeTooltip);
    expect(
      tester.widget<TextField>(find.byType(TextField)).decoration!.hintText,
      '在当前目录中搜索文件',
    );

    await tester.enterText(find.byType(TextField), 'jei');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(repository.searchCalls.last, ('', 'jei', FileSearchScope.current));
    expect(find.text('jei-1.21.1.jar'), findsOneWidget);
    expect(find.text('tacz-1.21.1.jar'), findsNothing);
    // 本层结果同样标出来源；路径行显示完整虚拟路径。
    expect(find.text('来自 jei-1.21.1.jar'), findsOneWidget);
    expect(
      find.textContaining('mods/jei-1.21.1-19.21.0.247.jar'),
      findsNothing,
    );

    // 回车提交在桌面上会让输入框失焦；重新点一下输入框再验证标签不抢焦点。
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(
      _fieldDecoration(tester).border!.top,
      const BorderSide(color: Color(0xFF6E98AD), width: 1.5),
    );

    // 点「全局」：用输入框里的关键字重搜，结果来自不同目录并各自显示来源。
    await tester.tap(find.byKey(const ValueKey('manager-search-scope-global')));
    await tester.pumpAndSettle();
    expect(repository.searchCalls.last, ('', 'jei', FileSearchScope.global));
    expect(_tagBackground(tester, 'global'), const Color(0xFFD5E3E9));
    expect(_tagBackground(tester, 'current'), Colors.transparent);
    expect(find.text('jei-1.21.1.jar'), findsOneWidget);
    expect(find.text('来自 jei-1.21.1.jar'), findsOneWidget);
    expect(find.text('来自 mods/jei-1.21.1-19.21.0.247.jar'), findsOneWidget);
    expect(find.text('来自 mods/sub/jei-addon.jar'), findsOneWidget);
    expect(find.text('来自 config/jei.toml'), findsOneWidget);
    final pathTooltip = tester.widget<Tooltip>(
      find.ancestor(
        of: find.text('来自 mods/jei-1.21.1-19.21.0.247.jar'),
        matching: find.byType(Tooltip),
      ),
    );
    expect(pathTooltip.message, '来自 mods/jei-1.21.1-19.21.0.247.jar');
    _expectUnifiedTooltipStyle(pathTooltip);
    // 点标签不会把输入框的焦点夺走，整个外壳仍然亮着。
    expect(
      _fieldDecoration(tester).border!.top,
      const BorderSide(color: Color(0xFF6E98AD), width: 1.5),
    );

    // 跨目录结果的右键操作必须落在完整路径上，而不是「当前目录 + 文件名」。
    final crossDirTile = find.ancestor(
      of: find.text('来自 mods/jei-1.21.1-19.21.0.247.jar'),
      matching: find.byType(FileTile),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(crossDirTile),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await gesture.up();
    await tester.pumpAndSettle();
    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();
    expect(editedPath, 'mods/jei-1.21.1-19.21.0.247.jar');

    // 点「下层」：提示文案和选中态跟着变，并用 subtree 重新请求。
    await tester.tap(
      find.byKey(const ValueKey('manager-search-scope-subtree')),
    );
    await tester.pumpAndSettle();
    expect(repository.searchCalls.last, ('', 'jei', FileSearchScope.subtree));
    expect(_tagBackground(tester, 'subtree'), const Color(0xFFD5E3E9));
    expect(
      tester.widget<TextField>(find.byType(TextField)).decoration!.hintText,
      '搜索当前层及所有下层目录',
    );

    // 没有命中时显示空态而不是旧结果。
    await tester.enterText(find.byType(TextField), 'nothing');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('没有找到匹配的文件'), findsOneWidget);
    expect(find.text('来自 jei-1.21.1.jar'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
