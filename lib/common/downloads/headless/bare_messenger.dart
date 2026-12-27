import 'dart:async';
import 'dart:typed_data' show ByteData;
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show BinaryMessenger, MessageHandler;

/// Flutter's way to Kotlin without any of its bindings. Those are made for an
/// app: they ask for the keyboard, the text fields and the state of a screen
/// that isn't there.
final class BareMessenger extends BinaryMessenger {
  const BareMessenger();

  @override
  Future<ByteData?> send(String channel, ByteData? message) {
    final answer = Completer<ByteData?>();
    ui.PlatformDispatcher.instance.sendPlatformMessage(
      channel,
      message,
      answer.complete,
    );
    return answer.future;
  }

  @override
  void setMessageHandler(String channel, MessageHandler? handler) {
    if (handler == null) return ui.channelBuffers.clearListener(channel);
    ui.channelBuffers.setListener(channel, (message, answer) async {
      ByteData? said;
      try {
        said = await handler(message);
      } finally {
        // Kotlin waits for it, whatever has happened.
        answer(said);
      }
    });
  }

  @override
  Future<void> handlePlatformMessage(
    String channel,
    ByteData? data,
    ui.PlatformMessageResponseCallback? callback,
  ) async => ui.channelBuffers.push(channel, data, callback ?? (_) {});
}
