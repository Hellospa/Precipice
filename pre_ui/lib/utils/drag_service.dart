import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart';

/// `data`: 前一个`String`为读取的文件名 , 后一个`String`为读取的文件内容
class DragState {
  final bool dragging;
  final List<(String, Uint8List)> data;

  DragState({required this.dragging, required this.data});

  DragState copyWith({bool? dragging, List<(String, Uint8List)>? data}) {
    return DragState(
      dragging: dragging ?? this.dragging,
      data: data ?? this.data,
    );
  }
}

class DragService {
  DragService._();

  static final instance = DragService._();

  final ValueNotifier<DragState> dragging = ValueNotifier(
    DragState(dragging: false, data: []),
  );

  void Function(Event event) dragStart = (Event event) {};
  void Function(Event event) dragEnd = (Event event) {};
  void Function(Event event) drop = (Event event) {};

  void init() async {
    dragStart = (Event event) {
      debugPrint('dragStart triggered');
      dragging.value = DragState(dragging: true, data: []);
    };
    dragEnd = (Event event) {
      debugPrint('dragEnd triggered');
      dragging.value = DragState(dragging: false, data: []);
    };
    drop = (Event event) {
      debugPrint('drop triggered');
      final coustom = event as CustomEvent;
      final details = Map<String, dynamic>.from(
        coustom.detail.dartify()! as Map,
      );

      List<(String, Uint8List)> results = [];
      for (final item in details['files'] as List<dynamic>) {
        final file = Map<String, dynamic>.from(item as Map);
        final fileName = file['name'] as String;
        final fileContent = (file['data'] as JSUint8Array).toDart;
        results.add((fileName, fileContent));
      }
      dragging.value = DragState(dragging: false, data: results);
    };

    window.addEventListener('flutter_dragstart', dragStart.toJS);
    window.addEventListener('flutter_dragend', dragEnd.toJS);
    window.addEventListener('flutter_drop', drop.toJS);
  }

  void dispose() {
    window.removeEventListener('flutter_dragstart', dragStart.toJS);
    window.removeEventListener('flutter_dragend', dragEnd.toJS);
    window.removeEventListener('flutter_drop', drop.toJS);
  }
}
