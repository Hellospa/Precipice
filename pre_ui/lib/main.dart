import 'package:flutter/material.dart';
import 'package:pre_ui/core/i18n/locale_controller.dart';
import 'package:pre_ui/core/storage/app_preferences.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/manager/manager.dart';
import 'package:pre_ui/manager/manager_background.dart';
import 'package:pre_ui/utils/drag_service.dart';
import 'package:pre_ui/utils/pcolors.dart';

void main() async {
  // SharedPreferences 是插件，必须先有 binding 再初始化。
  WidgetsFlutterBinding.ensureInitialized();

  // 本地存储：整个进程只初始化这一次，之后可以用 getXxxSync 同步读。
  await AppPreferences.instance.init();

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
            colorScheme: ColorScheme.light(primary: PColors.primaryColor),
          ),
          home: Scaffold(
            // body: FileManager()
            body: Stack(children: [Manager()]),
          ),
        );
      },
    );
  }
}
