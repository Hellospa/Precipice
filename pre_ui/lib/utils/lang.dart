import 'dart:convert';
import 'package:flutter/services.dart';

Map<String, String> lang = {};
Map<String, String> defLang = {};
String currentLang = "en_us";

Future<void> loadLang(String langCode) async {
  if (lang.isEmpty) {
    currentLang = "en_us";
  } else {
    currentLang = langCode;
  }

  final langData = await rootBundle.loadString("assets/langs/$langCode.json");
  final jsonData = jsonDecode(langData) as Map<String, dynamic>;
  lang = jsonData.map((key, value) => MapEntry(key, value.toString()));
}

String translated(String key) {
  if (lang.containsKey(key)) {
    return lang[key] ?? key;
  } else {
    return key;
  }
}

void initLangList() async {
  final defFile = await rootBundle.loadString("assets/langs/def.json");
  final defData = jsonDecode(defFile) as Map<String, dynamic>;
  defLang = defData['langs'] as Map<String, String>;
}
