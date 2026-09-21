import 'package:pre_ui/core/api/api_exception.dart';
import 'package:pre_ui/core/api/auth_repository.dart';
import 'package:pre_ui/utils/message_service.dart';
import 'package:flutter/foundation.dart';

/// 登录状态与提交逻辑；页面只负责展示表单与结果文案。
class AuthController extends ChangeNotifier {
  AuthController({AuthRepository? repository})
    : _repository = repository ?? AuthRepository();

  final AuthRepository _repository;

  bool _submitting = false;
  bool _disposed = false;

  bool get submitting => _submitting;

  Future<AuthOutcome> login(String password) async {
    if (_submitting) {
      return AuthOutcome.success;
    }
    _submitting = true;
    _notify();
    try {
      final result = await _repository.login(password);
      return result.outcome;
    } on ApiException catch (error) {
      MsgStackData().pushError(error);
      return error.statusCode == 401
          ? AuthOutcome.invalidCredentials
          : AuthOutcome.connectivityError;
    } finally {
      _submitting = false;
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
