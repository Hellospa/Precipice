import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pre_ui/core/api/file_repository.dart';
import 'package:pre_ui/core/controllers/buffer_controller.dart';
import 'package:pre_ui/core/controllers/file_browser_controller.dart';
import 'package:pre_ui/core/models/buffer_task.dart';
import 'package:pre_ui/core/models/element_data.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/manager/file.dart';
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
  @override
  Future<List<BufferTask>> listBuffer({String? version}) async => const [];
}

void main() {
  testWidgets('文件右键菜单有编辑项，点击把路径回调给 Manager', (tester) async {
    tester.view.physicalSize = const Size(1000, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final browser = FileBrowserController(repository: _FakeFileRepository());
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
    await tester.pump();

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(FileTile)),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await gesture.up();
    await tester.pumpAndSettle();

    expect(find.text('编辑'), findsOneWidget);
    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();

    expect(editedPath, 'a.jar');
  });
}
