import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pre_ui/core/api/advanced_repository.dart';
import 'package:pre_ui/core/api/auth_repository.dart';
import 'package:pre_ui/core/api/version_repository.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/setup/setup_page.dart';

class _FakeAdvanced extends AdvancedRepository {
  String minecraftDir = '';
  String? lastElevatedPassword;
  final List<String> covered = [];
  int scans = 0;
  bool completed = false;

  @override
  Future<ElevationSession> reauth(String password) async {
    lastElevatedPassword = password;
    return (
      token: 'elevated-$password',
      expiresAt: DateTime.now().add(const Duration(minutes: 10)),
    );
  }

  @override
  Future<AdvancedInfo> info(String elevatedToken) async => (
    minecraftDir: minecraftDir,
    coveredDirs: List.of(covered),
    copyThreadCount: 4,
    httpsEnabled: false,
    passwordIsDefault: true,
    currentVersion: '',
  );

  @override
  Future<String> setMinecraftDir(String token, String minecraftDir) async {
    this.minecraftDir = minecraftDir;
    return minecraftDir;
  }

  @override
  Future<Map<String, String>> scanCoveredDirs(
    String elevatedToken, {
    String? minecraftDir,
  }) async {
    scans++;
    return const {'mods': 'must', 'config': 'must', 'shaderpacks': 'optional'};
  }

  @override
  Future<List<String>> addCoveredDir(String token, String dir) async {
    covered.add(dir);
    return List.of(covered);
  }

  @override
  Future<CopyFromResult> copyFrom(String elevatedToken) async =>
      (version: 'copy-1', name: 'copy-1', created: true);

  @override
  Future<void> completeSetup(String elevatedToken) async {
    completed = true;
  }

  @override
  Future<void> lock(String elevatedToken) async {}
}

class _FakeVersions extends VersionRepository {
  String? running;

  @override
  Future<String> setRunning(String version) async {
    running = version;
    return version;
  }
}

class _FakeAuth extends AuthRepository {
  _FakeAuth({this.passwordSet = false});

  /// 服务端是不是已经有密码了。
  final bool passwordSet;

  final List<String> initialPasswords = [];
  final List<String> logins = [];

  @override
  Future<bool> hasPassword() async => passwordSet;

  @override
  Future<void> setInitialPassword(String password) async {
    initialPasswords.add(password);
  }

  @override
  Future<LoginResult> login(String password) async {
    logins.add(password);
    return const LoginResult(AuthOutcome.success);
  }
}

Widget _host(Widget child) {
  return MaterialApp(
    locale: const Locale('zh'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    routes: {'/manager': (_) => const Scaffold(body: Text('manager-page'))},
    // 网格背景是无限循环动画，测试里把 ticker 关掉，pumpAndSettle 才能结束。
    home: TickerMode(enabled: false, child: child),
  );
}

void _useLargeSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1000, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Widget _page({
  required _FakeAdvanced advanced,
  VersionRepository? versions,
  AuthRepository? auth,
  String? initialPassword,
}) {
  return SetupPage(
    initialPassword: initialPassword,
    advancedRepository: advanced,
    versionRepository: versions ?? _FakeVersions(),
    authRepository: auth ?? _FakeAuth(),
  );
}

Future<void> _tapPrimary(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('setup-primary')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('没有密码：一步步设密码、目录、同步目录、首次扫描，最后进管理器', (tester) async {
    _useLargeSurface(tester);
    final advanced = _FakeAdvanced();
    final auth = _FakeAuth();
    final versions = _FakeVersions();

    await tester.pumpWidget(
      _host(_page(advanced: advanced, auth: auth, versions: versions)),
    );
    await tester.pumpAndSettle();

    // 第 1 步：设置密码（带默认密码的风险提示）。
    expect(find.byKey(const ValueKey('setup-password')), findsOneWidget);
    expect(find.textContaining('一直没有改过'), findsOneWidget);
    expect(find.textContaining('第 1 步'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('setup-password')),
      'bootstrap-pass-1',
    );
    await tester.enterText(
      find.byKey(const ValueKey('setup-confirm-password')),
      'bootstrap-pass-1',
    );
    await _tapPrimary(tester);

    expect(auth.initialPasswords, ['bootstrap-pass-1']);
    // 设完直接换提权 token，下一步就是目录，不会再让设一次密码。
    expect(advanced.lastElevatedPassword, 'bootstrap-pass-1');
    expect(find.byKey(const ValueKey('setup-dir')), findsOneWidget);
    expect(find.byKey(const ValueKey('setup-password')), findsNothing);

    // 第 2 步：Minecraft 目录，回车等于「继续」。
    await tester.enterText(find.byKey(const ValueKey('setup-dir')), r'D:\MC');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(advanced.minecraftDir, r'D:\MC');
    expect(advanced.scans, greaterThan(0));
    expect(find.byKey(const ValueKey('setup-candidate-mods')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('setup-candidate-shaderpacks')),
      findsOneWidget,
    );

    // 第 3 步：must 的默认勾好，再补一个 optional 的；这一步靠回车「继续」。
    await tester.tap(find.byKey(const ValueKey('setup-candidate-shaderpacks')));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(advanced.covered, containsAll(['mods', 'config', 'shaderpacks']));

    // 第 4 步：首次扫描 + 设为当前版本。
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(versions.running, 'copy-1');
    expect(find.textContaining('copy-1'), findsOneWidget);

    // 第 5 步：完成 → 标记已配置并进管理器。
    await _tapPrimary(tester);

    expect(advanced.completed, isTrue);
    expect(find.text('manager-page'), findsOneWidget);
  });

  testWidgets('已有密码且带着密码进来：自动解锁，直接到目录步骤', (tester) async {
    _useLargeSurface(tester);
    final advanced = _FakeAdvanced();

    await tester.pumpWidget(
      _host(
        _page(
          advanced: advanced,
          auth: _FakeAuth(passwordSet: true),
          initialPassword: 'pw',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(advanced.lastElevatedPassword, 'pw');
    expect(find.byKey(const ValueKey('setup-dir')), findsOneWidget);
    expect(find.byKey(const ValueKey('setup-password')), findsNothing);
    expect(find.byKey(const ValueKey('setup-unlock-password')), findsNothing);
  });

  testWidgets('已有密码但没带密码进来：先输当前密码解锁', (tester) async {
    _useLargeSurface(tester);
    final advanced = _FakeAdvanced();

    await tester.pumpWidget(
      _host(_page(advanced: advanced, auth: _FakeAuth(passwordSet: true))),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('setup-unlock-password')), findsOneWidget);
    expect(find.byKey(const ValueKey('setup-password')), findsNothing);

    await tester.enterText(
      find.byKey(const ValueKey('setup-unlock-password')),
      'pw',
    );
    await _tapPrimary(tester);

    expect(advanced.lastElevatedPassword, 'pw');
    expect(find.byKey(const ValueKey('setup-dir')), findsOneWidget);
  });

  testWidgets('稍后再说直接进管理器，不标记完成', (tester) async {
    _useLargeSurface(tester);
    final advanced = _FakeAdvanced();

    await tester.pumpWidget(
      _host(
        _page(
          advanced: advanced,
          auth: _FakeAuth(passwordSet: true),
          initialPassword: 'pw',
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('setup-skip')));
    await tester.pumpAndSettle();

    expect(advanced.completed, isFalse);
    expect(find.text('manager-page'), findsOneWidget);
  });
}
