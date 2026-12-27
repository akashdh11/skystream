/// What CloudStream's plugins ask the system for that the app shows itself
/// (plan 2F-8, Ruling 2F-54): a link it opens comes to the app as the engine's
/// `openUrl` event, and on the JVM engines (the desktops and iOS) a plugin's
/// toast and a text it copies or shares as `toast` and `copy`. Android shows
/// its own toasts and copies. One of the runtime's engine listeners.
library;

import 'dart:async';

import 'package:cs3_engine/cs3_engine.dart' show Cs3Client;
import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId;

import 'cloudstream_engine_listener.dart';

/// What a [CloudStreamNotice] asks for.
enum CloudStreamNoticeKind {
  /// A toast: its text, under the plugin's name.
  toast,

  /// A text for the clipboard: a plugin's copy, or its share.
  copy,

  /// A link the plugin opened.
  link,
}

/// One thing a plugin asked the system for that the app shows itself, as the
/// runtime's `notices` give it.
///
/// Its [text] is the plugin's: a toast's words, a copied text, a link's
/// address. It is never logged, and [toString] leaves it out.
@immutable
final class CloudStreamNotice {
  const CloudStreamNotice({
    required this.kind,
    required this.plugin,
    required this.text,
    required this.inScreen,
    this.id,
  });

  final CloudStreamNoticeKind kind;

  /// The name of the plugin that asked: its registered source's, or
  /// `CloudStream` when the engine couldn't tell which, or names one that
  /// isn't registered.
  final String plugin;

  /// The plugin that asked; null where [plugin] is only `CloudStream`. It
  /// holds what its repository's address makes: it is never shown or logged.
  final ExtensionId? id;

  /// The toast's words, the text to copy, or the link's address.
  final String text;

  /// Whether the plugin had a screen of its own open as it asked: the person
  /// is in it.
  final bool inScreen;

  @override
  bool operator ==(Object other) =>
      other is CloudStreamNotice &&
      other.kind == kind &&
      other.plugin == plugin &&
      other.id == id &&
      other.text == text &&
      other.inScreen == inScreen;

  @override
  int get hashCode => Object.hash(kind, plugin, id, text, inScreen);

  @override
  String toString() =>
      'CloudStreamNotice(${kind.name}, $plugin'
      '${inScreen ? ', in its screen' : ''})';
}

/// Turns the engine's `toast`, `copy` and `openUrl` events (`text`, `text`
/// and `url`, each with the asking plugin's path and the session of the
/// screen it has open, when it has one) into [CloudStreamNotice]s on
/// [notices], from its making to [close] (Ruling 2F-54).
///
/// A notice's plugin is told by [_pluginOf], the runtime's registered source
/// for the event's path, spelled the way the runtime spells paths; an event
/// with no text is no notice. The runtime's `_onEvent` passes on only the
/// events of the engine running now.
final class CloudStreamNoticeLink implements CloudStreamEngineListener {
  CloudStreamNoticeLink({required this._pluginOf});

  final ({ExtensionId id, String name})? Function(String path) _pluginOf;
  final _notices = StreamController<CloudStreamNotice>.broadcast();

  /// The name of a notice whose plugin isn't known.
  static const _unknownPlugin = 'CloudStream';

  /// Each notice, as its event comes. A broadcast stream, which ends at
  /// [close].
  Stream<CloudStreamNotice> get notices => _notices.stream;

  /// Nothing to tell a new engine.
  @override
  Future<void> engineStarted(Cs3Client client) async {}

  @override
  void onEvent(Cs3Client client, Map<String, dynamic> event) {
    if (_notices.isClosed) return;
    final (kind, field) = switch (event['event']) {
      'toast' => (CloudStreamNoticeKind.toast, 'text'),
      'copy' => (CloudStreamNoticeKind.copy, 'text'),
      'openUrl' => (CloudStreamNoticeKind.link, 'url'),
      _ => (null, null),
    };
    if (kind == null) return;
    final text = event[field];
    if (text is! String) return;
    final path = event['plugin'];
    final plugin = path is String ? _pluginOf(path) : null;
    _notices.add(
      CloudStreamNotice(
        kind: kind,
        plugin: plugin?.name ?? _unknownPlugin,
        id: plugin?.id,
        text: text,
        inScreen: event['session'] != null,
      ),
    );
  }

  /// A notice is the engine's say alone: nothing is held for it.
  @override
  void engineStopped(Cs3Client client) {}

  /// Ends [notices]. Not waited for: a paused listener would hold the end.
  @override
  Future<void> close() async {
    if (!_notices.isClosed) unawaited(_notices.close());
  }
}
