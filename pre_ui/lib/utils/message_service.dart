import 'dart:async';

import 'package:flutter/material.dart';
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

class MessageData {
  final MessageType type;
  final String message;
  final DateTime timestamp;
  final int id;

  /// Duration in seconds for the message to be displayed. Default is 4 seconds. If null, the message will be displayed indefinitely.
  final double? duration;

  MessageData({
    required this.type,
    required this.message,
    required this.timestamp,
    required this.id,
    this.duration = 4.0,
  });

  MessageData copyWith({
    MessageType? type,
    String? message,
    DateTime? timestamp,
    int? id,
    double? duration,
  }) {
    return MessageData(
      type: type ?? this.type,
      message: message ?? this.message,
      timestamp: timestamp ?? this.timestamp,
      id: id ?? this.id,
      duration: duration ?? this.duration,
    );
  }

  @override
  String toString() {
    return 'MessageData(type: $type, message: $message, timestamp: $timestamp, id: $id, duration: $duration)';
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
    final pushed = MessageData(
      id: _messageCount,
      type: type,
      message: message,
      duration: duration,
      timestamp: DateTime.now(),
    );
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
          return _buildMessageWidget(event.message, animation);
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
          height: 1000,
          child: AnimatedList(
            key: _listKey,
            initialItemCount: MsgStackData().messages.length,
            itemBuilder: (context, index, animation) {
              return _buildMessageWidget(
                MsgStackData().messages[index],
                animation,
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildMessageWidget(MessageData message, Animation<double> animation) {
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
                    message.message,
                    style: TextStyle(color: PColors.darkTextColor),
                  ),
                ),
                Spacer(),
                PreicpreIconButton(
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

  Color getPrimaryColor(MessageType type) {
    return switch (type) {
      MessageType.error => PColors.roseRed,
      MessageType.warn => PColors.lightOrange,
      MessageType.info => PColors.lightBlue,
    };
  }
}
