import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pre_ui/core/api/file_repository.dart';
import 'package:pre_ui/core/controllers/buffer_controller.dart';
import 'package:pre_ui/core/controllers/file_browser_controller.dart';
import 'package:pre_ui/core/models/buffer_task.dart';
import 'package:pre_ui/core/models/element_data.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/manager/buffer_dialog.dart';
import 'package:pre_ui/manager/file_manager.dart';
import 'package:share/share.dart';

class _FakeFileRepository extends FileRepository {
  @override
  Future<List<ElementData>> list({
    required String path,
    String? version,
  }) async {
    return const [
      ElementData(name: 'a.jar', syncMode: SyncMode.must, isDirectory: false),
    ];
  }
}

class _FakeBufferRepository extends FileRepository {
  _FakeBufferRepository(this.tasks);

  final List<BufferTask> tasks;

  @override
  Future<List<BufferTask>> listBuffer({String? version}) async {
    return List.of(tasks);
  }
}

Widget _host(FileManager manager) {
  return MaterialApp(
    locale: const Locale('zh'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: manager),
  );
}

void main() {
  testWidgets('工具栏有带计数的缓冲区入口，点击能打开面板', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final browser = FileBrowserController(repository: _FakeFileRepository());
    final buffer = BufferController(
      repository: _FakeBufferRepository(const [
        BufferTask(path: 'mods/a.jar', operation: 'add'),
        BufferTask(path: 'mods/b.jar', operation: 'delete'),
      ]),
    );
    addTearDown(browser.dispose);
    addTearDown(buffer.dispose);

    browser.restoreVersion('v1');
    await browser.reload();
    await buffer.refresh('v1');

    await tester.pumpWidget(
      _host(FileManager(controller: browser, bufferController: buffer)),
    );
    await tester.pump();

    // 徽标显示待发布数量，工具栏布局没有溢出。
    expect(find.byIcon(Icons.inbox_rounded), findsOneWidget);
    expect(
      find.descendant(of: find.byType(Badge), matching: find.text('2')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    await tester.tap(find.byIcon(Icons.inbox_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(BufferDialog), findsOneWidget);
    expect(find.text('mods/a.jar'), findsOneWidget);
    expect(find.text('mods/b.jar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
