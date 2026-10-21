import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/manager/file.dart';
import 'package:pre_ui/manager/tile_context_menu.dart';
import 'package:share/share.dart';

/// 用鼠标右键点击 [finder] 命中的组件。
Future<void> _secondaryTap(WidgetTester tester, Finder finder) {
  return tester.tap(
    finder,
    buttons: kSecondaryButton,
    kind: PointerDeviceKind.mouse,
  );
}

Widget _host(Widget child) {
  return MaterialApp(
    locale: const Locale('zh'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: Center(child: SizedBox(width: 400, child: child)),
    ),
  );
}

/// 只在弹出的菜单里找文案，避免和 tile 自身的同名文字（如同步模式标签）混淆。
Finder _menuText(String label) {
  return find.descendant(
    of: find.byType(TileContextMenu),
    matching: find.text(label),
  );
}

void main() {
  testWidgets('右键文件 tile 弹出菜单，选中项回调生效', (tester) async {
    SyncMode? changed;

    await tester.pumpWidget(
      _host(
        Builder(
          builder: (context) => FileTile(
            fileName: 'optifine.jar',
            syncMode: SyncMode.must,
            onSecondaryTap: (position) =>
                showTileContextMenu(context, position, [
                  TileMenuItem.header('同步模式'),
                  for (final mode in SyncMode.values)
                    TileMenuItem.action(
                      syncModeLabel(AppLocalizations.of(context), mode),
                      onSelected: () => changed = mode,
                    ),
                ]),
          ),
        ),
      ),
    );

    // 左键点 tile 不应该弹菜单。
    expect(find.text('忽略'), findsNothing);

    await _secondaryTap(tester, find.byType(FileTile));
    await tester.pumpAndSettle();

    expect(find.byType(TileContextMenu), findsOneWidget);
    expect(_menuText('同步模式'), findsOneWidget);
    expect(_menuText('必须'), findsOneWidget);
    expect(_menuText('可选'), findsOneWidget);
    expect(_menuText('忽略'), findsOneWidget);

    await tester.tap(_menuText('忽略'));
    await tester.pumpAndSettle();

    expect(changed, SyncMode.ignore);
    expect(find.byType(TileContextMenu), findsNothing);
    expect(find.text('忽略'), findsNothing);
  });

  testWidgets('右键目录 tile 弹出菜单，返回上级项可用', (tester) async {
    var tapped = 0;

    await tester.pumpWidget(
      _host(
        Builder(
          builder: (context) => DirectoryTile(
            directoryName: 'shaderpacks',
            onSecondaryTap: (position) =>
                showTileContextMenu(context, position, [
                  TileMenuItem.action(
                    AppLocalizations.of(context).tileMenuOpen,
                    onSelected: () => tapped++,
                  ),
                  TileMenuItem.action(
                    AppLocalizations.of(context).tileMenuCopyPath,
                    onSelected: () => tapped++,
                  ),
                ]),
          ),
        ),
      ),
    );

    await _secondaryTap(tester, find.byType(DirectoryTile));
    await tester.pumpAndSettle();

    expect(_menuText('打开'), findsOneWidget);
    expect(_menuText('复制路径'), findsOneWidget);

    await tester.tap(_menuText('打开'));
    await tester.pumpAndSettle();

    expect(tapped, 1);
  });

  testWidgets('未传 onSecondaryTap 时右键不弹菜单', (tester) async {
    await tester.pumpWidget(
      _host(const DirectoryTile(directoryName: 'shaderpacks')),
    );

    await _secondaryTap(tester, find.byType(DirectoryTile));
    await tester.pumpAndSettle();

    expect(find.byType(TileContextMenu), findsNothing);
  });

  testWidgets('挂上右键手势后，左键点击目录仍然生效', (tester) async {
    var opened = 0;

    await tester.pumpWidget(
      _host(
        Builder(
          builder: (context) => DirectoryTile(
            directoryName: 'shaderpacks',
            onTap: () => opened++,
            onSecondaryTap: (position) => showTileContextMenu(
              context,
              position,
              [TileMenuItem.action('打开', onSelected: () {})],
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('shaderpacks'));
    await tester.pumpAndSettle();

    expect(opened, 1);
    expect(find.byType(TileContextMenu), findsNothing);
  });

  testWidgets('菜单入场动画：透明度 50%→100%，大小 90%→100%', (tester) async {
    await tester.pumpWidget(
      _host(
        Builder(
          builder: (context) => DirectoryTile(
            directoryName: 'mods',
            onSecondaryTap: (position) => showTileContextMenu(
              context,
              position,
              [TileMenuItem.action('打开', onSelected: () {})],
            ),
          ),
        ),
      ),
    );

    await _secondaryTap(tester, find.byType(DirectoryTile));
    await tester.pump(); // 动画第 0 帧

    final fade = tester
        .widget<FadeTransition>(
          find
              .ancestor(
                of: find.byType(TileContextMenu),
                matching: find.byType(FadeTransition),
              )
              .first,
        )
        .opacity;
    final scale = tester
        .widget<ScaleTransition>(
          find
              .ancestor(
                of: find.byType(TileContextMenu),
                matching: find.byType(ScaleTransition),
              )
              .first,
        )
        .scale;

    expect(fade.value, closeTo(0.5, 0.001));
    expect(scale.value, closeTo(0.9, 0.001));

    await tester.pumpAndSettle();

    expect(fade.value, closeTo(1.0, 0.001));
    expect(scale.value, closeTo(1.0, 0.001));
  });

  testWidgets('菜单左上角落在鼠标位置上', (tester) async {
    await tester.pumpWidget(
      _host(
        Builder(
          builder: (context) => DirectoryTile(
            directoryName: 'mods',
            onSecondaryTap: (position) => showTileContextMenu(
              context,
              position,
              [TileMenuItem.action('打开', onSelected: () {})],
            ),
          ),
        ),
      ),
    );

    final pointer = tester.getCenter(find.byType(DirectoryTile));
    await _secondaryTap(tester, find.byType(DirectoryTile));
    await tester.pumpAndSettle();

    final menuTopLeft = tester.getTopLeft(find.byType(TileContextMenu));
    expect(menuTopLeft.dx, closeTo(pointer.dx, 1));
    expect(menuTopLeft.dy, closeTo(pointer.dy, 1));
  });

  testWidgets('菜单贴近屏幕右下角时收回屏幕内', (tester) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomRight,
            child: SizedBox(
              width: 200,
              child: Builder(
                builder: (context) => DirectoryTile(
                  directoryName: 'mods',
                  onSecondaryTap: (position) =>
                      showTileContextMenu(context, position, [
                        for (var i = 0; i < 6; i++)
                          TileMenuItem.action('项目 $i', onSelected: () {}),
                      ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await _secondaryTap(tester, find.byType(DirectoryTile));
    await tester.pumpAndSettle();

    final menu = tester.getRect(find.byType(TileContextMenu));
    expect(menu.left, greaterThanOrEqualTo(8));
    expect(menu.top, greaterThanOrEqualTo(8));
    expect(menu.right, lessThanOrEqualTo(800 - 8));
    expect(menu.bottom, lessThanOrEqualTo(600 - 8));
  });
}
