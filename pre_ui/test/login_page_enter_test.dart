import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/login/login.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 登录页最小宿主：只关心“回车是否提交、跳转到哪”，管理器用占位页。
/// 登录页背景 Grid 是无限循环动画，不能用 pumpAndSettle，统一用固定帧推进。
Widget _host() {
  return MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    routes: {
      '/setup': (_) => const Scaffold(body: Text('setup-page')),
      '/manager': (_) => const Scaffold(body: Text('manager-page')),
    },
    home: const LoginPage(),
  );
}

http.Response _okResponse() =>
    http.Response('{"ok":true,"data":{"token":"token-1"}}', 200);

/// 登录之后会再查一次 `/api/overview` 判断要不要走首次配置。
http.Response _statsResponse() =>
    http.Response('{"ok":true,"data":{"initialized":true}}', 200);

/// 推进到页面稳定：grid 一直有动画，只能按固定时长 pump。
Future<void> _settleFrames(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('回车键直接提交登录表单', (tester) async {
    final requests = <http.Request>[];

    await http.runWithClient(
      () async {
        await tester.pumpWidget(_host());
        await tester.enterText(find.byType(TextField), 'secret');
        await tester.testTextInput.receiveAction(TextInputAction.go);
        await _settleFrames(tester);
      },
      () => MockClient((request) async {
        requests.add(request);
        return request.url.path.endsWith('/api/overview')
            ? _statsResponse()
            : _okResponse();
      }),
    );

    // 登录 + 查一次服务端状态。
    expect(requests, hasLength(2));
    expect(find.text('manager-page'), findsOneWidget);
  });

  testWidgets('服务端还没设密码时，直接去首次配置页', (tester) async {
    await http.runWithClient(
      () async {
        await tester.pumpWidget(_host());
        await tester.enterText(find.byType(TextField), 'anything');
        await tester.testTextInput.receiveAction(TextInputAction.go);
        await _settleFrames(tester);
      },
      () => MockClient(
        (_) async => http.Response(
          '{"ok":false,"error":{"code":"not_configured",'
          '"message":"No password configured yet"}}',
          409,
        ),
      ),
    );

    expect(find.text('setup-page'), findsOneWidget);
  });

  testWidgets('请求进行中再按回车不会重复提交', (tester) async {
    final requests = <http.Request>[];
    final pending = Completer<http.Response>();

    await http.runWithClient(
      () async {
        await tester.pumpWidget(_host());
        await tester.enterText(find.byType(TextField), 'secret');

        await tester.testTextInput.receiveAction(TextInputAction.go);
        await tester.pump();
        expect(requests, hasLength(1));

        // 第一次请求还没回来时再按一次：应被 submitting 挡住。
        await tester.testTextInput.receiveAction(TextInputAction.go);
        await tester.pump();
        expect(requests, hasLength(1));

        pending.complete(_okResponse());
        await _settleFrames(tester);
      },
      () => MockClient((request) {
        requests.add(request);
        return pending.future;
      }),
    );

    expect(find.text('manager-page'), findsOneWidget);
  });
}
