import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pre_ui/core/api/api_exception.dart';
import 'package:pre_ui/core/api/file_repository.dart';
import 'package:pre_ui/core/controllers/file_browser_controller.dart';
import 'package:pre_ui/core/models/file_content.dart';
import 'package:pre_ui/core/settings/app_settings.dart';
import 'package:pre_ui/core/storage/app_preferences.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/manager/text_editor_panel.dart';
import 'package:pre_ui/utils/editor_line_number_gutter.dart';
import 'package:share/share.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeFileRepository extends FileRepository {
  _FakeFileRepository({this.file = const FileContent(), this.error});

  FileContent file;
  ApiException? error;
  String? readPath;
  String? readVersion;

  @override
  Future<FileContent> read({required String path, String? version}) async {
    readPath = path;
    readVersion = version;
    final error = this.error;
    if (error != null) {
      throw error;
    }
    return file;
  }
}

Future<FileBrowserController> _pumpEditor(
  WidgetTester tester,
  _FakeFileRepository repository, {
  VoidCallback? onClose,
}) async {
  final controller = FileBrowserController(repository: repository);
  controller.restoreVersion('v1');
  addTearDown(controller.dispose);

  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('zh'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SizedBox(
          width: 360,
          height: 600,
          child: TextEditorPanel(
            path: 'config/a.toml',
            version: 'v1',
            controller: controller,
            onClose: onClose ?? () {},
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return controller;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppPreferences.instance.debugResetForTest();
    AppSettings.instance.resetForTest();
  });

  testWidgets('文本文件显示编辑器，标题是文件名', (tester) async {
    final repository = _FakeFileRepository(
      file: const FileContent(content: 'a = 1\n', size: 6),
    );
    final controller = await _pumpEditor(tester, repository);

    expect(find.text('a.toml'), findsOneWidget);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, 'a = 1\n');
    expect(repository.readPath, 'config/a.toml');
    expect(repository.readVersion, 'v1');
    expect(controller.fileTasks.getHistory(), isEmpty);
  });

  testWidgets('字重和行号设置会应用到编辑器', (tester) async {
    await AppSettings.instance.setEditorFontWeight(FontWeight.w700);
    await AppSettings.instance.setEditorLineCountEnabled(true);

    await _pumpEditor(
      tester,
      _FakeFileRepository(file: const FileContent(content: 'a = 1\nb = 2\n')),
    );

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.style!.fontWeight, FontWeight.w700);
    expect(find.byType(EditorLineNumberGutter), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'x\ny');
    await tester.pump();
    expect(find.byType(EditorLineNumberGutter), findsOneWidget);

    // 设置立即生效：关掉后行号 gutter 消失。
    await AppSettings.instance.setEditorLineCountEnabled(false);
    await tester.pump();
    expect(find.byType(EditorLineNumberGutter), findsNothing);
  });

  testWidgets('保存把修改加入待上传队列', (tester) async {
    final repository = _FakeFileRepository(
      file: const FileContent(content: 'a = 1\n', size: 6),
    );
    final controller = await _pumpEditor(tester, repository);

    await tester.enterText(find.byType(TextField), 'a = 2\n');
    await tester.pump();
    await tester.tap(find.byTooltip('保存'));
    await tester.pump();

    final tasks = controller.fileTasks.getHistory();
    expect(tasks, hasLength(1));
    expect(tasks.single.path, 'config/a.toml');
    expect(tasks.single.type, FileTaskType.modify);
    expect(utf8.decode(tasks.single.appendData), 'a = 2\n');

    // 让消息条的超时定时器跑完，避免测试结束时有 pending timer。
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('二进制文件只显示无法编辑的提示', (tester) async {
    final repository = _FakeFileRepository(
      file: const FileContent(binary: true, size: 16),
    );
    await _pumpEditor(tester, repository);

    expect(find.text('二进制文件无法编辑'), findsOneWidget);
    expect(find.text('请在本地使用对应的工具打开。'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    final save = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.save_rounded),
    );
    expect(save.onPressed, isNull);
  });

  testWidgets('超过大小上限的文件显示对应提示', (tester) async {
    final repository = _FakeFileRepository(
      file: const FileContent(tooLarge: true, size: 2 * 1024 * 1024),
    );
    await _pumpEditor(tester, repository);

    expect(find.text('文件过大，暂不支持在线编辑。'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('读取失败后可以重试', (tester) async {
    final repository = _FakeFileRepository(
      error: ApiException(code: ApiErrorCode.notFound),
    );
    await _pumpEditor(tester, repository);

    expect(find.text('无法读取文件内容。'), findsOneWidget);

    repository.error = null;
    repository.file = const FileContent(content: 'ok');
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('ok'), findsOneWidget);
  });

  testWidgets('没有修改时关闭直接回调', (tester) async {
    var closed = 0;
    await _pumpEditor(
      tester,
      _FakeFileRepository(file: const FileContent(content: 'a = 1')),
      onClose: () => closed++,
    );

    await tester.tap(find.byTooltip('关闭'));
    await tester.pumpAndSettle();

    expect(closed, 1);
  });

  testWidgets('有未保存修改时关闭先确认', (tester) async {
    var closed = 0;
    await _pumpEditor(
      tester,
      _FakeFileRepository(file: const FileContent(content: 'a = 1')),
      onClose: () => closed++,
    );

    await tester.enterText(find.byType(TextField), 'a = 2');
    await tester.pump();
    await tester.tap(find.byTooltip('关闭'));
    await tester.pumpAndSettle();

    expect(find.text('放弃修改？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(closed, 0);

    await tester.tap(find.byTooltip('关闭'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('放弃修改'));
    await tester.pumpAndSettle();
    expect(closed, 1);
  });
}
