import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/manager/file.dart';
import 'package:share/share.dart';

/// 生成 DirectoryTile / FileTile 文字超出时的预览图(不比对基准图,不会因字体
/// 渲染差异而失败):
///
/// ```
/// flutter test test/tile_overflow_preview_test.dart
/// ```
///
/// 结果写在 `build/tile_overflow_preview.png`。
Future<void> _loadFont(String family, String path) async {
  final bytes = await File(path).readAsBytes();
  final loader = FontLoader(family)
    ..addFont(Future.value(ByteData.sublistView(bytes)));
  await loader.load();
}

void main() {
  setUpAll(() async {
    await _loadFont('FiraCode-Regular', 'assets/font/FiraCode-Regular.ttf');
    await _loadFont('HarmonyOS_Sans', 'assets/font/HarmonyOS_Sans_Medium.ttf');
  });

  testWidgets('导出 tile 文字溢出预览图', (tester) async {
    // 逻辑尺寸 1040x960,配合 FittedBox 2 倍放大,出图更清晰。
    tester.view.physicalSize = const Size(1040, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const TileOverflowPreview(),
      ),
    );

    await tester.runAsync(() async {
      for (final path in [
        'assets/images/manager/folder.png',
        'assets/images/manager/code-file.png',
      ]) {
        await precacheImage(
          AssetImage(path),
          tester.element(find.byType(TileOverflowPreview)),
        );
      }
    });
    await tester.pumpAndSettle();

    final Uint8List? bytes = await tester.runAsync<Uint8List>(() async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(TileOverflowPreview.boundaryKey),
      );
      final ui.Image image = await boundary.toImage();
      final ByteData? data = await image.toByteData(
        format: ui.ImageByteFormat.png,
      );
      image.dispose();
      return data!.buffer.asUint8List();
    });

    final output = File('build/tile_overflow_preview.png');
    output.parent.createSync(recursive: true);
    output.writeAsBytesSync(bytes!);

    expect(output.lengthSync(), greaterThan(0));
  });
}

/// 预览用的页面:同一组长名字在不同宽度下的表现。
class TileOverflowPreview extends StatelessWidget {
  const TileOverflowPreview({super.key});

  static const Key boundaryKey = ValueKey('tile-overflow-preview');

  static const String longDir = 'shaderpacks_1.19.2_ultra_plus_beta';
  static const String longFile = 'very_long_mod_name_1.20.1_fabric.jar';

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      key: boundaryKey,
      child: Material(
        color: const Color(0xFFEAF1F7),
        child: SizedBox.expand(
          child: FittedBox(
            fit: BoxFit.contain,
            child: SizedBox(width: 520, height: 470, child: _content()),
          ),
        ),
      ),
    );
  }

  Widget _content() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        const _Caption('宽 400:放得下,完整显示'),
        SizedBox(
          width: 400,
          child: DirectoryTile(directoryName: longDir, onTap: () {}),
        ),
        SizedBox(
          width: 400,
          child: FileTile(fileName: longFile, syncMode: SyncMode.must),
        ),
        const SizedBox(height: 8),
        const _Caption('宽 190:放不下,末尾 ...'),
        SizedBox(
          width: 190,
          child: DirectoryTile(directoryName: longDir, onTap: () {}),
        ),
        SizedBox(
          width: 190,
          child: FileTile(fileName: longFile, syncMode: SyncMode.optional),
        ),
        SizedBox(
          width: 190,
          child: FileTile(fileName: 'optifine.jar', syncMode: SyncMode.ignore),
        ),
        const SizedBox(height: 8),
        const _Caption('宽 170:更窄'),
        SizedBox(
          width: 170,
          child: DirectoryTile(directoryName: longDir, onTap: () {}),
        ),
        SizedBox(
          width: 170,
          child: FileTile(fileName: longFile, syncMode: SyncMode.must),
        ),
      ],
    );
  }
}

class _Caption extends StatelessWidget {
  const _Caption(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 11,
        color: Color(0xFF6B7C8C),
        fontFamily: 'FiraCode-Regular',
      ),
    );
  }
}
