import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pre_ui/core/api/advanced_repository.dart';
import 'package:pre_ui/core/api/api_exception.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/settings/advanced_section.dart';
import 'package:pre_ui/utils/message_service.dart';

class _FakeAdvancedRepository extends AdvancedRepository {
  int infoCalls = 0;
  int copyCalls = 0;
  bool locked = false;

  @override
  Future<ElevationSession> reauth(String password) async {
    if (password != 'pw') {
      throw ApiException(code: ApiErrorCode.unauthorized, statusCode: 401);
    }
    return (
      token: 'elevated-token',
      expiresAt: DateTime.now().add(const Duration(minutes: 10)),
    );
  }

  @override
  Future<AdvancedInfo> info(String elevatedToken) async {
    infoCalls++;
    return (
      minecraftDir: r'D:\MC',
      coveredDirs: const ['mods'],
      copyThreadCount: 4,
      httpsEnabled: false,
      passwordIsDefault: false,
      currentVersion: 'v1',
    );
  }

  @override
  Future<List<String>> addCoveredDir(String token, String dir) async {
    return ['mods', dir];
  }

  @override
  Future<List<String>> removeCoveredDir(String token, String dir) async {
    return ['mods'];
  }

  @override
  Future<String> setMinecraftDir(String token, String minecraftDir) async {
    return minecraftDir;
  }

  @override
  Future<CopyFromResult> copyFrom(String elevatedToken) async {
    copyCalls++;
    return (version: 'copy-1', name: 'copy-1', created: true);
  }

  @override
  Future<void> lock(String elevatedToken) async {
    locked = true;
  }
}

Widget _host(Widget child) {
  return MaterialApp(
    locale: const Locale('zh'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: Stack(
        children: [
          Padding(padding: const EdgeInsets.all(24), child: child),
          MessageStack(),
        ],
      ),
    ),
  );
}

Future<void> _unlock(WidgetTester tester) async {
  await tester.tap(find.text('点击解锁高级操作'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), 'pw');
  await tester.tap(find.widgetWithText(TextButton, '解锁'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('高级入口默认被提示 overlay 盖住，密码正确后解锁', (tester) async {
    final repository = _FakeAdvancedRepository();
    await tester.pumpWidget(_host(AdvancedSection(repository: repository)));

    expect(find.text('需要管理员密码'), findsOneWidget);
    expect(find.text('点击解锁高级操作'), findsOneWidget);

    await tester.tap(find.text('点击解锁高级操作'));
    await tester.pumpAndSettle();
    expect(find.text('验证管理员密码'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'bad');
    await tester.tap(find.widgetWithText(TextButton, '解锁'));
    await tester.pumpAndSettle();
    expect(find.text('管理员密码错误，请重试。'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'pw');
    await tester.tap(find.widgetWithText(TextButton, '解锁'));
    await tester.pumpAndSettle();

    expect(repository.infoCalls, 1);
    expect(find.text('Minecraft 目录'), findsOneWidget);
    expect(find.text('执行'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, '锁定'));
    await tester.pumpAndSettle();
    expect(find.text('需要管理员密码'), findsOneWidget);
    expect(repository.locked, isTrue);
  });

  testWidgets('离开设置页后高级权限自动锁定', (tester) async {
    final repository = _FakeAdvancedRepository();
    await tester.pumpWidget(_host(AdvancedSection(repository: repository)));
    await _unlock(tester);
    expect(find.text('Minecraft 目录'), findsOneWidget);

    await tester.pumpWidget(
      _host(AdvancedSection(active: false, repository: repository)),
    );
    await tester.pumpAndSettle();

    expect(find.text('需要管理员密码'), findsOneWidget);
  });

  testWidgets('copyFrom 确认后调用仓库并提示新版本', (tester) async {
    final repository = _FakeAdvancedRepository();
    await tester.pumpWidget(_host(AdvancedSection(repository: repository)));
    await _unlock(tester);

    await tester.tap(find.widgetWithText(TextButton, '执行'));
    await tester.pumpAndSettle();
    expect(find.text('重新扫描并生成版本？'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(TextButton, '执行'),
      ),
    );
    await tester.pumpAndSettle();

    expect(repository.copyCalls, 1);
    expect(find.textContaining('已生成版本 copy-1'), findsOneWidget);

    // 让消息条的超时计时器走完。
    await tester.pump(const Duration(seconds: 5));
  });
}
