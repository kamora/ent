import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The mouse captured for looking around, on macOS (`macos/Runner/MainFlutterWindow.swift`): while [captured], the
/// cursor is hidden and held still, and each move's distance reaches [onMove] in points.
class Mouse {
  Mouse() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'released') {
        captured.value = false;
      }
    });
    _moves = const EventChannel('fps/mouse/moves').receiveBroadcastStream().listen((move) {
      final [dx, dy] = (move as List).cast<double>();
      onMove?.call(dx, dy);
    });
  }

  static const _channel = MethodChannel('fps/mouse');

  late final StreamSubscription<dynamic> _moves;

  /// Whether the mouse is captured.
  final ValueNotifier<bool> captured = ValueNotifier(false);

  /// Hears each move while captured.
  void Function(double dx, double dy)? onMove;

  Future<void> capture() async {
    await _channel.invokeMethod<void>('capture');
    captured.value = true;
  }

  Future<void> release() async {
    await _channel.invokeMethod<void>('release');
    captured.value = false;
  }

  void dispose() {
    _moves.cancel();
    captured.dispose();
  }
}
