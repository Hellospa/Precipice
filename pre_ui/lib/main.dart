import 'package:flutter/material.dart';
import 'package:pre_ui/manager/drop_overlay.dart';
import 'package:pre_ui/manager/file_manager.dart';
import 'package:pre_ui/manager/manager_background.dart';
import 'package:pre_ui/utils/drag_service.dart';
import 'package:pre_ui/utils/pcolors.dart';
import 'package:pre_ui/utils/message_service.dart';
import 'package:pre_ui/utils/lang.dart' as lang;
import 'package:pre_ui/manager/version_view.dart';
import 'package:share/version_data.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ManagerBackground.init();
  await lang.loadLang("en_us");
  DragService.instance.init();
  runApp(MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: ThemeData(
        fontFamily: 'HarmonyOS_Sans',
        colorScheme: ColorScheme.light(primary: PColors.primaryColor),
      ),
      home: Scaffold(
        // body: FileManager()
        body: Stack(
          children: [
            ManagerBackground(),
            
            MessageStack(),
            ValueListenableBuilder(
              valueListenable: DragService.instance.dragging,
              builder: (_, dragging, _) {
                return dragging.dragging
                    ? DropOverlay()
                    : const SizedBox.shrink();
              },
            ),
          ],
        ),
      ),
    );
  }
}
