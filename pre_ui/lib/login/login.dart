import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:pre_ui/utils/lang.dart' as lang;
import 'package:pre_ui/login/grid.dart';
import 'package:pre_ui/utils/server.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  _LoginPageState createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  String loginText = lang.translated('login_text_normal');
  final TextEditingController _controller = TextEditingController();
  GlobalKey<_ShakingTextState> shakingTextKey = GlobalKey<_ShakingTextState>();
  bool _obscureText = true;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          MoveGrid(),
          Center(
            child: Container(
              width: 600,
              height: 400,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.2),
                    blurRadius: 10,
                    spreadRadius: 5,
                    offset: Offset(2, 2),
                  ),
                ],
              ),
              child: Column(
                children: [
                  SizedBox(height: 40),
                  Text(
                    lang.translated("login_title"),
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 40),
                  ),
                  SizedBox(height: 60),
                  Row(
                    children: [
                      Padding(padding: EdgeInsets.only(right: 82)),
                      SizedBox(
                        width: 400,
                        height: 48,
                        child: TextField(
                          obscureText: _obscureText,
                          controller: _controller,
                          decoration: InputDecoration(
                            labelText: lang.translated(
                              "login_textfield_placeholder",
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              gapPadding: 10,
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        icon: Icon(
                          _obscureText
                              ? Icons.visibility
                              : Icons.visibility_off,
                        ),
                        onPressed: () {
                          setState(() {
                            _obscureText = !_obscureText;
                          });
                        },
                      ),
                    ],
                  ),
                  SizedBox(height: 4),
                  ShakingText(loginText, key: shakingTextKey),
                  SizedBox(height: 30),
                  SizedBox(
                    width: 400,
                    height: 48,
                    child: ElevatedButton(
                      child: Text(
                        lang.translated("login_button"),
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      onPressed: () async {
                        final prefs = await SharedPreferences.getInstance();

                        final response = await postData(
                          '/login',
                          {'password': _controller.text},
                          true,
                          prefs: prefs,
                        );
                        if (response == null) {
                          return;
                        }
                        if (response.statusCode == 200 ||
                            response.statusCode == 400) {
                          if (response.statusCode == 200) {
                            final data = jsonDecode(response.body);
                            await prefs.setString('token', data['token']);
                          }
                          setState(() {
                            loginText = lang.translated('login_text_success');
                          });
                        } else {
                          shakingTextKey.currentState?.shake();
                          setState(() {
                            loginText = lang.translated('login_text_error');
                          });
                        }
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ShakingText extends StatefulWidget {
  final String text;
  const ShakingText(this.text, {super.key});
  @override
  _ShakingTextState createState() => _ShakingTextState();
}

class _ShakingTextState extends State<ShakingText>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctl;
  late final Animation<double> _xAnim;
  late final Animation<Color?> _colorAnim;

  @override
  void initState() {
    super.initState();
    _ctl = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: 600),
    );
    _xAnim = TweenSequence([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: -8.0), weight: 1),
      TweenSequenceItem(tween: Tween(begin: -8.0, end: 8.0), weight: 2),
      TweenSequenceItem(tween: Tween(begin: 8.0, end: -6.0), weight: 2),
      TweenSequenceItem(tween: Tween(begin: -6.0, end: 6.0), weight: 2),
      TweenSequenceItem(tween: Tween(begin: 6.0, end: 0.0), weight: 1),
    ]).animate(CurvedAnimation(parent: _ctl, curve: Curves.easeOut));
    _colorAnim = TweenSequence([
      TweenSequenceItem(
        tween: ColorTween(begin: Colors.grey, end: Colors.red),
        weight: 1,
      ),
      TweenSequenceItem(
        tween: ColorTween(begin: Colors.red, end: Colors.grey),
        weight: 5,
      ),
    ]).animate(CurvedAnimation(parent: _ctl, curve: Curves.easeInOut));
  }

  void shake() => _ctl.forward(from: 0);

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctl,
      builder: (context, child) {
        return Transform.translate(
          offset: Offset(_xAnim.value, 0),
          child: Text(
            widget.text,
            style: TextStyle(fontSize: 12, color: _colorAnim.value),
          ),
        );
      },
    );
  }
}
