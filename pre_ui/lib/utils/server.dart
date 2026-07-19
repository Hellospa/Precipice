import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'package:pre_ui/utils/message_service.dart';

const String serverUrl = 'http://localhost:9090';

Future<http.Response?> postData(
  String url,
  Map<String, dynamic> body,
  bool isSecure, {
  SharedPreferences? prefs,
}) async {
  final String fullUrl = '$serverUrl/$url';
  String token = 'unknown';
  if (isSecure) {
    final SharedPreferences prefs1 =
        prefs ?? await SharedPreferences.getInstance();
    token = prefs1.getString('token') ?? 'unknown';
  }
  try {
    final response = await http.post(
      Uri.parse(fullUrl),
      headers: {
        'Content-Type': "application/json",
        "Authorization": "Bearer $token",
      },
      body: jsonEncode(body),
    );
    if (response.statusCode != 200) {
      networkError(response.statusCode);
    }

    return response;
  } catch (e) {
    MsgStackData().push(
      MessageType.error,
      "Could not connect '$serverUrl', please check your internet connection or server status.",
      duration: null
    );
    return null;
  }
}

void networkError(int responseCode) {
  switch (responseCode) {
    case 404:
      MsgStackData().push(
        MessageType.error,
        'Path not found, please check your path.',
      );
      break;
    case 500:
      MsgStackData().push(
        MessageType.error,
        'Internal server error. Please try again later or contact the administrator.',
      );
      break;
    case 400:
      MsgStackData().push(
        MessageType.error,
        'Bad request, please check your request parameters. You can also contact the devs -> Placeholder.',
      );
      break;
    case 403:
    default:
      MsgStackData().push(
        MessageType.error,
        'Network error, please try again later or contact the administrator.',
      );
      break;
  }
}
