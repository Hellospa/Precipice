import 'package:flutter/material.dart';
import 'package:pre_ui/lang.dart' as lang;
import 'package:pre_ui/login/login.dart';
import 'package:pre_ui/manager/file.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await lang.loadLang("en_us");
  runApp(MyApp());
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: ThemeData(
        fontFamily: 'HarmonyOS_Sans',
        colorScheme: ColorScheme.light(),
      ),
      home: Scaffold(body: FileManager()),
    );
  }
}
