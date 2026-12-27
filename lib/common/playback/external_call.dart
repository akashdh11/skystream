/// What another maker's player is started with: an intent, an address or a
/// command, worked out from the table in `external_players.dart` and started by
/// `external_start.dart`.
///
/// ## A stranger's words
///
/// The link, its title and its headers come from a site or from an extension,
/// and go into another program's start. So:
/// - only an address goes out, an [ExternalVideo.address] that is none gives no
///   call: a word that begins with `-` would be an option of the player, and
///   `file:`, `intent:` or `javascript:` would open something else;
/// - each of them is one value of the call, encoded where the call is an
///   address itself. No shell ever reads it;
/// - a title or a header with a line break is left out: behind it another
///   header could hide.
///
/// A path is taken for a file of this device, whoever wrote it. Hand over one
/// that the app itself knows, a saved copy's say, and never one that an
/// extension gave.
library;

import 'package:collection/collection.dart' show DeepCollectionEquality;
import 'package:flutter/foundation.dart' show immutable;
import 'package:skystream/common/playback/external_players.dart';

/// What another player is to play.
@immutable
final class ExternalVideo {
  const ExternalVideo({
    required this.address,
    this.title,
    this.at,
    this.headers = const {},
  });

  /// `http(s)`, another scheme that a player takes, `content://`, or a file's
  /// path.
  final String address;

  /// What the player shows for it: "Glass Harbor · S1 E4".
  final String? title;

  /// Where to go on, or null for the start.
  final Duration? at;

  /// The headers the link was found with.
  final Map<String, String> headers;
}

/// One player's start, with nothing left to decide.
///
/// Plain values, compared by their content. Its own text names the [player]
/// alone, since the rest may hold a key.
@immutable
sealed class ExternalCall {
  const ExternalCall();

  /// The player, as the log names it.
  String get player;

  /// All that makes this call the one it is.
  List<Object> get _content;

  static const _equality = DeepCollectionEquality();

  @override
  bool operator ==(Object other) =>
      other is ExternalCall &&
      other.runtimeType == runtimeType &&
      _equality.equals(other._content, _content);

  @override
  int get hashCode => Object.hash(runtimeType, _equality.hash(_content));
}

/// Android: a view of [address] as `video/*`, sent to [package] alone.
final class AndroidIntentCall extends ExternalCall {
  const AndroidIntentCall({
    required this.package,
    required this.address,
    this.extras = const {},
  });

  final String package;

  /// An address, or a file's path, for which the app's file provider has an
  /// address that the player may read.
  final String address;

  /// The intent's extras by their names: a text, an int, a list of texts (a
  /// `String[]` there) or a map of texts (a `Bundle`).
  final Map<String, Object> extras;

  @override
  String get player => package;

  @override
  List<Object> get _content => [package, address, extras];

  @override
  String toString() => 'AndroidIntentCall($player)';
}

/// iOS: an address that the player opens itself, with the link in it.
final class IosAddressCall extends ExternalCall {
  const IosAddressCall(this.address);

  final String address;

  /// Its scheme.
  @override
  String get player => address.substring(0, address.indexOf(':'));

  @override
  List<Object> get _content => [address];

  @override
  String toString() => 'IosAddressCall($player)';
}

/// iOS: the system's sheet for the file at [path], where the person taps the
/// player, since no app there takes a path.
final class IosOpenInCall extends ExternalCall {
  const IosOpenInCall(this.path, {required this.scheme});

  final String path;

  /// The scheme of the player they chose. It says whether that one is here:
  /// the sheet comes up without it too, and names other apps.
  final String scheme;

  @override
  String get player => scheme;

  @override
  List<Object> get _content => [path, scheme];

  @override
  String toString() => 'IosOpenInCall($player)';
}

/// macOS: `open -a` with [app] and [address].
final class MacOpenCall extends ExternalCall {
  const MacOpenCall({required this.app, required this.address});

  final String app;
  final String address;

  @override
  String get player => app;

  @override
  List<Object> get _content => [app, address];

  @override
  String toString() => 'MacOpenCall($player)';
}

/// Windows, Linux, and mpv on macOS: a program with its [arguments], each of
/// them one, whatever is in it.
final class CommandCall extends ExternalCall {
  const CommandCall({
    required this.command,
    this.paths = const [],
    this.arguments = const [],
  });

  /// The program, as the `PATH` knows it.
  final String command;

  /// Where else it may be, in the order to look.
  final List<String> paths;

  final List<String> arguments;

  @override
  String get player => command;

  @override
  List<Object> get _content => [command, paths, arguments];

  @override
  String toString() => 'CommandCall($player)';
}

/// The call that has the player of [start] play [video], or null when it can't
/// take it at all: its address is none, or none for this player.
ExternalCall? externalCallOf(ExternalStart start, ExternalVideo video) {
  final address = _Address.of(video.address);
  if (address == null) return null;
  final title = _titleOf(video.title);
  final at = start.takesPlace ? _placeOf(video.at) : null;
  final headers = _sendable(video.headers);
  return switch (start) {
    AndroidStart() => _androidCall(start, address, title, at, headers),
    IosStart() => _iosCall(start, address, title, at),
    MacAppStart() => _macCall(start, address),
    CommandStart() => _commandCall(start, address, title, at, headers),
  };
}

/// The names of [headers] that the player of [start] doesn't send on for
/// certain: a link that needs one of them may not play there.
///
/// Where nobody knows whether a player reads them, they count as lost
/// ([AndroidStart]). One without a name or a value has nothing to lose.
Set<String> headersLostBy(ExternalStart start, Map<String, String> headers) {
  final sent = _sendable(headers).keys.map(_idOf).toSet();
  bool arrives(String id) => switch (start.headers) {
    ExternalHeaders.none => false,
    ExternalHeaders.userAgentAndReferer => id == _userAgent || id == _referer,
    ExternalHeaders.any => true,
  };
  final lost = <String, String>{};
  for (final MapEntry(key: name, :value) in headers.entries) {
    if (name.trim().isEmpty || value.trim().isEmpty) continue;
    final id = _idOf(name);
    if (!sent.contains(id) || !arrives(id)) lost[id] = name.trim();
  }
  return lost.values.toSet();
}

AndroidIntentCall? _androidCall(
  AndroidStart start,
  _Address address,
  String? title,
  Duration? at,
  Map<String, String> headers,
) {
  if (address.kind == _Kind.windowsPath) return null;
  final position = at?.inMilliseconds;
  return AndroidIntentCall(
    package: start.package,
    address: address.text,
    extras: {
      if (title != null) ...{
        'title': title,
        'android.intent.extra.TITLE': title,
      },
      // An int there: MX Player reads no long.
      if (position != null && position <= 0x7fffffff) 'position': position,
      if (headers.isNotEmpty) ...{
        // MX Player's form.
        'headers': [
          for (final MapEntry(key: name, :value) in headers.entries) ...[
            name,
            value,
          ],
        ],
        // The two forms v2 sent for VLC and Just Player.
        'android.media.intent.extra.HTTP_HEADERS': headers,
        'android.media.intent.extra.HTTP_HEADERS_ARRAY': [
          for (final MapEntry(key: name, :value) in headers.entries)
            '$name: $value',
        ],
      },
    },
  );
}

ExternalCall? _iosCall(
  IosStart start,
  _Address address,
  String? title,
  Duration? at,
) {
  switch (address.kind) {
    case _Kind.path:
      return IosOpenInCall(address.text, scheme: start.scheme);
    case _Kind.windowsPath || _Kind.content:
      return null;
    case _Kind.link:
      if (start.webOnly && !address.text.startsWith('http')) return null;
  }
  return IosAddressCall(
    [
      start.prefix,
      start.encode(address.text),
      if (at != null) '${start.place}${at.inSeconds}',
      if ((title, start.title) case (final title?, final option?))
        '$option${Uri.encodeComponent(title)}',
    ].join(),
  );
}

MacOpenCall? _macCall(MacAppStart start, _Address address) =>
    switch (address.kind) {
      _Kind.link => MacOpenCall(app: start.app, address: address.text),
      _Kind.path => MacOpenCall(app: start.app, address: address.fileUri),
      _Kind.windowsPath || _Kind.content => null,
    };

CommandCall? _commandCall(
  CommandStart start,
  _Address address,
  String? title,
  Duration? at,
  Map<String, String> headers,
) {
  if (address.kind == _Kind.content) return null;
  return CommandCall(
    command: start.command,
    paths: start.paths,
    arguments: [
      if (at != null) '${start.place}${at.inSeconds}',
      if ((title, start.title) case (final title?, final option?))
        '$option$title',
      if (start.options case final options?)
        for (final MapEntry(key: name, :value) in headers.entries)
          ?switch (_idOf(name)) {
            _userAgent => '${options.userAgent}$value',
            _referer => '${options.referer}$value',
            _ => switch (options.field) {
              final field? => '$field$name: $value',
              null => null,
            },
          },
      if (start.endsOptions) '--',
      if (address.kind == _Kind.path) address.fileUri else address.text,
    ],
  );
}

/// What an address is, as far as a player's start cares.
enum _Kind {
  /// One that begins with a scheme that players take.
  link,

  /// One of an Android app's content.
  content,

  /// A file's path from the root, everywhere but on Windows.
  path,

  /// A file's path as Windows writes it, one on a network share included.
  windowsPath,
}

/// An [ExternalVideo.address] that may go out.
@immutable
final class _Address {
  const _Address(this.kind, this.text);

  /// What [address] is, or null when it is none.
  ///
  /// It is trimmed, and otherwise goes out as it is: a player reads it as ours
  /// does. A scheme alone is written small, since Android compares it letter by
  /// letter with those that a player says it takes.
  static _Address? of(String address) {
    final text = address.trim();
    // Another program's argument ends at it.
    if (text.contains('\u0000')) return null;
    if (_path.hasMatch(text)) return _Address(_Kind.path, text);
    if (_windowsPath.hasMatch(text)) return _Address(_Kind.windowsPath, text);
    final scheme = _scheme.firstMatch(text)?[1];
    if (scheme == null) return null;
    final small = scheme.toLowerCase();
    return _Address(
      small == 'content' ? _Kind.content : _Kind.link,
      text.replaceRange(0, scheme.length, small),
    );
  }

  /// From the root. Two slashes begin a link without its scheme, and on Windows
  /// the name of a computer.
  static final _path = RegExp('^/(?!/)');

  /// `C:\`, `C:/`, or `\\` and a computer's name.
  static final _windowsPath = RegExp(
    r'^(?:[a-z]:[\\/]|\\\\)',
    caseSensitive: false,
  );

  /// Something must follow the scheme.
  static final _scheme = RegExp(
    r'^(https?|rtmps?|rtsp|rtp|mms|ftp|content)://[^/\\?#\s]',
    caseSensitive: false,
  );

  final _Kind kind;
  final String text;

  /// A path as an address.
  ///
  /// `AppUtils.normalizeUrl` only puts `file://` before it, and a `#`, a `?` or
  /// a `%` in a file's name then cuts it: `open` finds no such file. A Windows
  /// path goes out as it is, since MPC-HC and MPC-BE open no address of a file.
  String get fileUri => Uri.file(text, windows: false).toString();
}

/// What would begin another line in a header, or end a program's argument.
final _broken = RegExp('[\r\n\u0000]');

String? _titleOf(String? title) =>
    title == null || title.contains(_broken) || title.trim().isEmpty
    ? null
    : title.trim();

Duration? _placeOf(Duration? at) =>
    at == null || at < const Duration(seconds: 1) ? null : at;

/// A header's name as it is compared: sites write it in any case, and `Referer`
/// also as it is spelled right.
String _idOf(String name) => switch (name.trim().toLowerCase()) {
  'referrer' => _referer,
  final id => id,
};

const _userAgent = 'user-agent';
const _referer = 'referer';

/// The headers that can go out, in the link's order. Of one name in two
/// spellings the last counts.
Map<String, String> _sendable(Map<String, String> headers) {
  final kept = <String, (String, String)>{};
  for (final MapEntry(key: name, :value) in headers.entries) {
    if (name.contains(_broken) || value.contains(_broken)) continue;
    if (name.trim().isEmpty || value.trim().isEmpty) continue;
    final spelled = name.trim();
    // A site knows no `Referrer`.
    final sent = spelled.toLowerCase() == 'referrer' ? 'Referer' : spelled;
    kept[_idOf(name)] = (sent, value);
  }
  return {for (final (name, value) in kept.values) name: value};
}
