import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show BrowserContextMenu;
import 'package:pre_ui/core/i18n/locale_controller.dart';
import 'package:pre_ui/core/settings/app_settings.dart';
import 'package:pre_ui/core/storage/app_preferences.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/login/login.dart';
import 'package:pre_ui/manager/manager_background.dart';
import 'package:pre_ui/setup/setup_page.dart';
import 'package:pre_ui/shell/app_shell.dart';
import 'package:pre_ui/utils/drag_service.dart';
import 'package:pre_ui/utils/pcolors.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kIsWeb) {
    await BrowserContextMenu.disableContextMenu();
  }

  await AppPreferences.instance.init();
  AppSettings.instance.load();

  await ManagerBackground.init();
  await LocaleController.instance.init();
  DragService.instance.init();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Locale?>(
      valueListenable: LocaleController.instance,
      builder: (context, locale, _) {
        return MaterialApp(
          locale: locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          theme: ThemeData(
            fontFamily: 'HarmonyOS_Sans',
            // 自带的 HarmonyOS Sans 只有拉丁字形，Web 上 CanvasKit 又没有系统字体
            // 回退，中文会渲染不出来；统一兜底到打包的 Noto Sans SC 子集。
            fontFamilyFallback: const ['NotoSansSC'],
            colorScheme: ColorScheme.light(primary: PColors.primaryColor),
          ),
          debugShowCheckedModeBanner: false,
          routes: {
            '/login': (context) => const LoginPage(),
            '/setup': (context) => SetupPage(
              initialPassword:
                  ModalRoute.of(context)?.settings.arguments as String?,
            ),
            '/manager': (context) => const AppShell(),
          },
          initialRoute: '/login',
        );
      },
    );
  }
}
