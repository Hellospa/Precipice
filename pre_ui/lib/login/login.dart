import 'package:flutter/material.dart';
import 'package:pre_ui/core/api/api_exception.dart';
import 'package:pre_ui/core/api/auth_repository.dart';
import 'package:pre_ui/core/api/overview_repository.dart';
import 'package:pre_ui/core/controllers/auth_controller.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/login/grid.dart';

enum _LoginMessage { normal, success, error }

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  _LoginPageState createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  _LoginMessage _message = _LoginMessage.normal;
  final TextEditingController _controller = TextEditingController();
  final AuthController _auth = AuthController();
  final OverviewRepository _overview = OverviewRepository();
  final GlobalKey<_ShakingTextState> shakingTextKey =
      GlobalKey<_ShakingTextState>();
  bool _obscureText = true;

  @override
  void initState() {
    super.initState();
    _auth.addListener(_onAuthChanged);
  }

  @override
  void dispose() {
    _auth.removeListener(_onAuthChanged);
    _controller.dispose();
    _auth.dispose();
    super.dispose();
  }

  void _onAuthChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  /// 提交入口：按钮点击与回车键共用，避免提交中被重复触发。
  Future<void> _submit() async {
    if (_auth.submitting) {
      return;
    }
    await _login();
  }

  Future<void> _login() async {
    final outcome = await _auth.login(_controller.text);
    if (!mounted) {
      return;
    }
    switch (outcome) {
      case AuthOutcome.success:
      case AuthOutcome.alreadyAuthenticated:
        setState(() {
          _message = _LoginMessage.success;
        });
        final needsSetup = await _needsSetup();
        if (!mounted) {
          return;
        }
        if (needsSetup) {
          // 服务端这次启动才生成默认配置：先走首次配置，别把人丢进空管理器。
          // 密码顺手带过去，省得刚输完又让输一遍。
          Navigator.pushReplacementNamed(
            context,
            '/setup',
            arguments: _controller.text,
          );
        } else {
          Navigator.pushNamed(context, '/manager');
        }
        return;
      case AuthOutcome.invalidCredentials:
        shakingTextKey.currentState?.shake();
        setState(() {
          _message = _LoginMessage.error;
        });
        return;
      case AuthOutcome.needsSetup:
        // 服务端还没有密码：先去首次配置页设一个，设完就能登录了。
        Navigator.pushReplacementNamed(context, '/setup');
        return;
      case AuthOutcome.connectivityError:
        // 网络/服务端错误文案已由 Controller 统一弹出，保持原提示。
        return;
    }
  }

  /// 服务端配置是不是这次启动才生成的。
  ///
  /// 查不到状态（老服务端没有这个接口 / 网络抖动）一律按“已初始化”处理，
  /// 不能因为一次失败就把用户带进首次配置。
  Future<bool> _needsSetup() async {
    try {
      final stats = await _overview.stats();
      return !stats.initialized;
    } on ApiException {
      return false;
    }
  }

  String _textFor(AppLocalizations l10n) {
    return switch (_message) {
      _LoginMessage.normal => l10n.loginTextNormal,
      _LoginMessage.success => l10n.loginTextSuccess,
      _LoginMessage.error => l10n.loginTextError,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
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
                  const SizedBox(height: 40),
                  Text(
                    l10n.loginTitle,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 40,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 60),
                  Row(
                    children: [
                      const Padding(padding: EdgeInsets.only(right: 82)),
                      SizedBox(
                        width: 400,
                        height: 48,
                        child: TextField(
                          obscureText: _obscureText,
                          controller: _controller,
                          textInputAction: TextInputAction.go,
                          onSubmitted: (_) => _submit(),
                          decoration: InputDecoration(
                            hintText: l10n.loginTextfieldPlaceholder,
                            hintStyle: const TextStyle(color: Colors.black54),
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
                          color: Colors.black87,
                        ),
                        onPressed: () {
                          setState(() {
                            _obscureText = !_obscureText;
                          });
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ShakingText(_textFor(l10n), key: shakingTextKey),
                  const SizedBox(height: 30),
                  SizedBox(
                    width: 400,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: _auth.submitting ? null : _submit,
                      child: _auth.submitting
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(
                              l10n.loginButton,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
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
      duration: const Duration(milliseconds: 600),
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
