import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pre_ui/core/api/file_repository.dart';
import 'package:pre_ui/core/controllers/buffer_controller.dart';
import 'package:pre_ui/core/models/buffer_task.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/manager/buffer_dialog.dart';
import 'package:share/share.dart';

/// 只实现缓冲区列表/发布的假仓库；发布后自己清空，模拟服务端行为。
class _FakeBufferRepository extends FileRepository {
  _FakeBufferRepository(this.tasks);

  List<BufferTask> tasks;

  @override
  Future<List<BufferTask>> listBuffer({String? version}) async {
    return List.of(tasks);
  }

  @override
  Future<({int applied, String version, String name})> publishBuffer({
    String? version,
  }) async {
    final count = tasks.length;
    tasks = [];
    return (applied: count, version: 'update-1', name: 'update-1');
  }
}

Widget _host(BufferController controller) {
  return MaterialApp(
    locale: const Locale('zh'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: BufferDialog(buffer: controller, version: 'v1'),
    ),
  );
}

/// 从一个按钮打开面板，便于拿到 [showBufferDialog] 的返回值。
Widget _openHost(BufferController controller, ValueChanged<String?> onClosed) {
  return MaterialApp(
    locale: const Locale('zh'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            onClosed(
              await showBufferDialog(
                context,
                buffer: controller,
                version: 'v1',
              ),
            );
          },
          child: const Text('open'),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('有改动时列出路径与操作，并且不溢出', (tester) async {
    final controller = BufferController(
      repository: _FakeBufferRepository([
        const BufferTask(path: 'mods/a.jar', operation: 'add'),
        const BufferTask(
          path: 'mods/old.jar',
          operation: 'rename',
          name: 'mods/new.jar',
        ),
        const BufferTask(
          path: 'mods/b.jar',
          operation: 'changeSyncMode',
          syncMode: SyncMode.ignore,
        ),
      ]),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(_host(controller));
    await tester.pump();
    await tester.pump();
    await tester.pump();

    expect(find.text('mods/a.jar'), findsOneWidget);
    expect(find.text('mods/old.jar'), findsOneWidget);
    expect(find.text('→ mods/new.jar'), findsOneWidget);
    expect(find.text('mods/b.jar'), findsOneWidget);
    expect(find.text('忽略'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('空缓冲区显示空状态和关闭按钮', (tester) async {
    final controller = BufferController(
      repository: _FakeBufferRepository(const []),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(_host(controller));
    await tester.pump();
    await tester.pump();

    expect(find.text('当前版本没有待发布的改动。'), findsOneWidget);
    expect(find.text('发布'), findsNothing);
    expect(find.text('丢弃'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('发布需要确认，成功后关闭面板并返回新版本名', (tester) async {
    final controller = BufferController(
      repository: _FakeBufferRepository([
        const BufferTask(path: 'mods/a.jar', operation: 'add'),
      ]),
    );
    addTearDown(controller.dispose);
    String? result;

    await tester.pumpWidget(_openHost(controller, (value) => result = value));

    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('mods/a.jar'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, '发布'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // 确认框：标题 + 确认按钮（面板上的发布按钮在背后，不会混淆）。
    expect(find.text('发布到新版本'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, '发布'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    expect(result, 'update-1');
    expect(controller.pending, 0);
    expect(find.text('mods/a.jar'), findsNothing);

    // 成功提示用的是 4 秒定时器，推进时间把它清掉，避免测试结束时报 pending timer。
    await tester.pump(const Duration(seconds: 5));
  });
}
