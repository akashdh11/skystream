import 'dart:convert';
import 'dart:isolate';

import 'package:meta/meta.dart';

import '../bridge/forwarded_channels.dart';
import '../protocol.dart';
import 'local_bridge.dart' show RegisterChannel;

/// Called with the size of each body a worker decodes. A test sets it in the
/// worker isolate to see which isolate the decode ran on (Review Focus 5).
@visibleForTesting
void Function(int bytes)? debugOnBodyDecoded;

/// The channels a slot forwards to the main isolate (plan 2D-7), by its kind
/// (Ruling 2E-2). Each call leaves as a [BridgeCall], and its [BridgeReply]
/// settles the plugin's promise.
/// - **`skyStream`**: HTTP, storage, preferences and captchas, under v2's
///   names and payloads (facts §3.5).
/// - **`nuvio`**: a run's `fetch` and its `Cloudflare.solve`
///   ([kNuvioForwardedChannels]).
///
/// The rules it keeps:
/// - **Answers.** A call with an `id` (`_dartAsyncCall`'s) waits for its
///   answer, which [answer] evaluates as `_resolveDartAsync` through the
///   slot's own entry. A write is never answered, as in v2. Every handler
///   returns at once, never a `Future`.
/// - **Bodies.** An HTTP body comes as bytes, which are decoded here as v2
///   decoded them (UTF-8, malformed bytes as U+FFFD), so no large body is
///   decoded on the main isolate (Ruling 2D-11, Review Focus 5). A
///   `nuvio_fetch` answer's body too.
/// - **Preferences.** `getPreference` is answered at once from the slot's
///   snapshot, and `setPreference` changes the snapshot before it is
///   forwarded to be stored (Ruling 2D-12a). Both only for a call that
///   carries a token: the main side checks the token itself (Ruling 2D-22).
/// - **Nothing is printed.** A payload that is not an object is dropped.
final class ForwardedBridge {
  /// The bridge of slot [slotId], of [kind], whose snapshot is
  /// [preferences]. Each call takes its id from [nextBridgeId], which the
  /// worker keeps unique across its slots, and leaves through [emit]. Answers
  /// run through [evaluate], the slot's entry, which does nothing once the
  /// slot is closed.
  ForwardedBridge({
    required this.slotId,
    required this.kind,
    required this.preferences,
    required this.nextBridgeId,
    required this.emit,
    required this.evaluate,
    this.stored,
  });

  final int slotId;

  /// The slot's kind, which names the channels it forwards.
  final JsSlotKind kind;
  final Map<String, String> preferences;
  final int Function() nextBridgeId;
  final void Function(JsEvent event) emit;
  final void Function(String script) evaluate;

  /// Hears each value a script gives a preference, before anything else runs.
  final void Function(String key, String value)? stored;

  /// The calls waiting for an answer, by bridge id: their channel, and the id
  /// of the plugin's promise.
  final _waiting = <int, (String, String)>{};
  bool _closed = false;

  /// Registers every channel the slot's kind forwards through [register].
  void register(RegisterChannel register) {
    switch (kind) {
      case JsSlotKind.skyStream:
        for (final channel in ForwardedChannel.all) {
          register(channel, switch (channel) {
            ForwardedChannel.getPreference => _getPreference,
            ForwardedChannel.setPreference => _setPreference,
            _ => (args) => _forwardObject(channel, args),
          });
        }
      case JsSlotKind.nuvio:
        for (final channel in kNuvioForwardedChannels) {
          register(channel, (args) => _forwardObject(channel, args));
        }
    }
  }

  /// Whether the call [bridgeId] is waiting for its answer here.
  bool isWaiting(int bridgeId) => _waiting.containsKey(bridgeId);

  /// Settles the plugin's promise with [reply]: its error, or its value with
  /// any body decoded into it. Whether a call here was waiting for it.
  bool answer(BridgeReply reply) {
    final waiting = _waiting.remove(reply.bridgeId);
    if (waiting == null) return false;
    final (channel, id) = waiting;
    final error = reply.error;
    if (error != null) {
      _resolve(id, error, isError: true);
      return true;
    }
    _resolve(id, switch (channel) {
      ForwardedChannel.httpRequest ||
      kNuvioFetchChannel => _withBody(reply.value, reply.bytes),
      ForwardedChannel.httpParallel => _withBodies(reply.value),
      _ => reply.value,
    });
    return true;
  }

  /// Forgets the calls waiting for an answer. Nothing is forwarded after this.
  void close() {
    _closed = true;
    _waiting.clear();
  }

  Object? _forwardObject(String channel, Object? args) {
    if (args is Map) _forward(channel, args);
    return null;
  }

  /// The snapshot's value of the key, at once, for a call with a token. The
  /// async form, which has an `id`, is forwarded: the main side reads the
  /// store and checks the token in full, as v2 did.
  Object? _getPreference(Object? args) {
    if (args is! Map) return null;
    if (args['id'] is String) {
      _forward(ForwardedChannel.getPreference, args);
      return null;
    }
    if (!carriesToken(args)) return null;
    final key = bridgeKeyOf(args['key']);
    return key == null ? null : preferences[key];
  }

  /// Changes the snapshot for a call with a token, as the main side will store
  /// the value, then forwards the call, which the main side stores only when
  /// its token is one of the slot's.
  Object? _setPreference(Object? args) {
    if (args is! Map) return null;
    final key = bridgeKeyOf(args['key']);
    if (key != null && carriesToken(args)) {
      final value = storedValueOf(args['value']);
      if (value == null) {
        preferences.remove(key);
      } else {
        preferences[key] = value;
        stored?.call(key, value);
      }
    }
    _forward(ForwardedChannel.setPreference, args);
    return null;
  }

  void _forward(String channel, Map<Object?, Object?> args) {
    if (_closed) return;
    final payload = <String, Object?>{
      for (final MapEntry(:key, :value) in args.entries) '$key': value,
    };
    final bridgeId = nextBridgeId();
    final id = payload['id'];
    if (id is String && _answered(channel)) {
      _waiting[bridgeId] = (channel, id);
    }
    emit(BridgeCall(bridgeId, slotId, channel, payload));
  }

  /// Whether a call on [channel] that carries an `id` waits for its answer:
  /// every one but a SkyStream write, which is never answered, as in v2.
  bool _answered(String channel) => switch (kind) {
    JsSlotKind.skyStream => ForwardedChannel.answered.contains(channel),
    JsSlotKind.nuvio => kNuvioForwardedChannels.contains(channel),
  };

  /// Settles promise [id] with [value], or rejects it with [value]. The value
  /// is encoded here, on the worker (audit W24).
  void _resolve(String id, Object? value, {bool isError = false}) {
    String json;
    try {
      json = jsonEncode(value);
    } on Object catch (error) {
      json = jsonEncode('bridge result not encodable: $error');
    }
    evaluate('_resolveDartAsync(${jsonEncode(id)}, $json, $isError)');
  }

  /// An `http_request` answer with its body, from [bytes], where v2's body
  /// was. A failure comes with no bytes, and its body as it is.
  static Object? _withBody(Object? value, TransferableTypedData? bytes) {
    if (bytes == null || value is! Map<Object?, Object?>) return value;
    return _replaceBody(value, _decode(bytes));
  }

  /// An `http_parallel` answer: each result with its body decoded in place.
  static Object? _withBodies(Object? value) {
    if (value is! List) return value;
    return [
      for (final result in value)
        switch (result) {
          final Map<Object?, Object?> map => switch (map['body']) {
            final TransferableTypedData bytes => _replaceBody(
              map,
              _decode(bytes),
            ),
            _ => map,
          },
          _ => result,
        },
    ];
  }

  /// [result] with [body] as its body, in the body's place: the key order is
  /// what a plugin that stringifies the answer sees.
  static Map<Object?, Object?> _replaceBody(
    Map<Object?, Object?> result,
    String body,
  ) {
    final out = <Object?, Object?>{...result};
    out['body'] = body;
    return out;
  }

  static String _decode(TransferableTypedData bytes) {
    final data = bytes.materialize().asUint8List();
    final text = utf8.decode(data, allowMalformed: true);
    debugOnBodyDecoded?.call(data.length);
    return text;
  }
}
