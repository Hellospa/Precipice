import 'dart:async';

import 'package:flutter/material.dart';
import 'package:pre_ui/core/api/api_exception.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'package:pre_ui/utils/pcolors.dart';
import 'package:pre_ui/utils/pwidgets.dart';

enum MessageType { error, warn, info }

enum MessageEventType { add, remove, keepAlive }

class MessageEvent {
  final MessageEventType type;
  final MessageData message;
  final int index;

  MessageEvent({
    required this.type,
    required this.message,
    required this.index,
  });

  @override
  String toString() {
    return 'MessageEvent(type: $type, message: $message, index: $index)';
  }
}

/// 消息内容：要么是直接展示的文案，要么是需要本地化的 API 错误。
sealed class MessageContent {
  const MessageContent();
}

/// 直接展示的文案（例如服务端返回的原文）。
class TextMessageContent extends MessageContent {
  const TextMessageContent(this.text);

  final String text;
}

/// 需要按当前语言翻译的 API 错误。
class ApiErrorMessageContent extends MessageContent {
  const ApiErrorMessageContent(this.code, [this.params = const {}]);

  final ApiErrorCode code;
  final Map<String, Object?> params;
}

class MessageData {
  final MessageType type;
  final MessageContent content;
  final DateTime timestamp;
  final int id;

  /// Duration in seconds for the message to be displayed. Default is 4 seconds. If null, the message will be displayed indefinitely.
  final double? duration;

  MessageData({
    required this.type,
    required this.content,
    required this.timestamp,
    required this.id,
    this.duration = 4.0,
  });

  MessageData copyWith({
    MessageType? type,
    MessageContent? content,
    DateTime? timestamp,
    int? id,
    double? duration,
  }) {
    return MessageData(
      type: type ?? this.type,
      content: content ?? this.content,
      timestamp: timestamp ?? this.timestamp,
      id: id ?? this.id,
      duration: duration ?? this.duration,
    );
  }

  @override
  String toString() {
    return 'MessageData(type: $type, content: $content, timestamp: $timestamp, id: $id, duration: $duration)';
  }
}

class MsgStackData with ChangeNotifier {
  int _messageCount = 0;
  List<MessageData> messages = [];
  final eventStream = StreamController<MessageEvent>.broadcast();

  MsgStackData._();

  static final MsgStackData _instance = MsgStackData._();

  factory MsgStackData() {
    return _instance;
  }

  void push(MessageType type, String message, {double? duration = 4.0}) {
    _add(
      MessageData(
        type: type,
        content: TextMessageContent(message),
        duration: duration,
        id: _messageCount,
        timestamp: DateTime.now(),
      ),
    );
  }

  /// 推送一个需要本地化的 API 错误。
  void pushError(ApiException error, {double? duration = 4.0}) {
    _add(
      MessageData(
        type: MessageType.error,
        content: ApiErrorMessageContent(error.code, error.params),
        duration: duration,
        id: _messageCount,
        timestamp: DateTime.now(),
      ),
    );
  }

  void _add(MessageData pushed) {
    final duration = pushed.duration;
    _messageCount++;
    messages.add(pushed);
    if (duration != null) {
      Future.delayed(Duration(milliseconds: (duration * 1000).round()), () {
        remove(pushed.id);
      });
    }
    eventStream.add(
      MessageEvent(
        type: MessageEventType.add,
        message: pushed,
        index: messages.length - 1,
      ),
    );
  }

  void remove(int id) {
    final index = messages.indexWhere((m) => m.id == id);
    if (index == -1) {
      return;
    }
    final removed = messages[index].copyWith();

    messages.removeAt(index);
    eventStream.add(
      MessageEvent(
        type: MessageEventType.remove,
        message: removed,
        index: index,
      ),
    );
  }
}

class MessageStack extends StatefulWidget {
  const MessageStack({super.key});

  @override
  _MessageStackState createState() => _MessageStackState();
}

class _MessageStackState extends State<MessageStack> {
  late StreamSubscription<MessageEvent> _subscription;
  final GlobalKey<AnimatedListState> _listKey = GlobalKey<AnimatedListState>();

  @override
  void initState() {
    _subscription = MsgStackData().eventStream.stream.listen((event) {
      if (event.type == MessageEventType.add) {
        _listKey.currentState?.insertItem(
          MsgStackData().messages.length - 1,
          duration: const Duration(milliseconds: 300),
        );
      } else if (event.type == MessageEventType.remove) {
        _listKey.currentState?.removeItem(event.index, (context, animation) {
          return _buildMessageWidget(context, event.message, animation);
        }, duration: const Duration(milliseconds: 300));
      }
    });
    super.initState();
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(8.0),
      child: Align(
        alignment: Alignment.topRight,
        child: SizedBox(
          width: 300,
          child: AnimatedList(
            key: _listKey,
            // 高度收缩到实际消息高度:空列表不占位,避免遮挡下方组件的鼠标事件。
            shrinkWrap: true,
            initialItemCount: MsgStackData().messages.length,
            itemBuilder: (context, index, animation) {
              return _buildMessageWidget(
                context,
                MsgStackData().messages[index],
                animation,
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildMessageWidget(
    BuildContext context,
    MessageData message,
    Animation<double> animation,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutBack,
      reverseCurve: Curves.easeInBack,
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: Offset(1.0, 0.0),
          end: Offset.zero,
        ).animate(curved),
        child: IntrinsicHeight(
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8.0),
              border: Border.all(
                color: getPrimaryColor(message.type),
                width: 2.0,
              ),
            ),
            padding: const EdgeInsets.all(8.0),
            margin: const EdgeInsets.symmetric(vertical: 4.0),
            child: Row(
              spacing: 4,
              children: [
                Image.asset(
                  switch (message.type) {
                    MessageType.error => 'assets/images/message/cross-48.png',
                    MessageType.warn => 'assets/images/message/warn-48.png',
                    MessageType.info => 'assets/images/message/info-48.png',
                  },
                  color: getPrimaryColor(message.type),
                  width: 24,
                  height: 24,
                ),
                spiltLine(getPrimaryColor(message.type)),
                Expanded(
                  child: Text(
                    _resolveContent(context, message.content),
                    style: TextStyle(color: PColors.darkTextColor),
                  ),
                ),
                Spacer(),
                PrecipiceIconButton(
                  child: Icon(Icons.close),
                  onPressed: () {
                    MsgStackData().remove(message.id);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget spiltLine(Color color) {
    return Container(
      width: 1,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Colors.transparent, color, color, Colors.transparent],
          stops: [0.0, 0.25, 0.75, 1.0],
        ),
      ),
    );
  }

  String _resolveContent(BuildContext context, MessageContent content) {
    final l10n = AppLocalizations.of(context);
    return switch (content) {
      TextMessageContent(:final text) => text,
      ApiErrorMessageContent(:final code, :final params) => _apiErrorText(
        l10n,
        code,
        params,
      ),
    };
  }

  String _apiErrorText(
    AppLocalizations l10n,
    ApiErrorCode code,
    Map<String, Object?> params,
  ) {
    final serverUrl = '${params['serverUrl'] ?? ''}';
    return switch (code) {
      ApiErrorCode.network => l10n.errorNetwork(serverUrl),
      ApiErrorCode.timeout => l10n.errorTimeout(serverUrl),
      ApiErrorCode.badRequest => l10n.errorBadRequest,
      ApiErrorCode.unauthorized => l10n.errorUnauthorized,
      ApiErrorCode.notFound => l10n.errorNotFound,
      ApiErrorCode.alreadyAuthenticated => l10n.errorAlreadyAuthenticated,
      ApiErrorCode.server => l10n.errorServer,
      ApiErrorCode.unknown => l10n.errorUnknown,
    };
  }

  Color getPrimaryColor(MessageType type) {
    return switch (type) {
      MessageType.error => PColors.roseRed,
      MessageType.warn => PColors.lightOrange,
      MessageType.info => PColors.lightBlue,
    };
  }
}
