import 'dart:typed_data';

import '../plain.dart';
import '../port.dart';
import 'versioned_file.dart';

/// What the app leaves for an engine that runs without it: the file `app.json`
/// beside the recipes (plan 5C, R3).
///
/// Without it such an engine does nothing. It would look names up in another way
/// than the person has set, and a site that only opens with DNS over HTTPS would
/// look busy.
final class AppBrief with Plain {
  const AppBrief({
    required this.settings,
    required this.witnesses,
    required this.language,
    required this.noMemory,
    required this.waiting,
    required this.paused,
    this.withoutLink = 0,
  });

  factory AppBrief.fromPlain(Object? plain) {
    final from = PlainReader(plain);
    return AppBrief(
      settings: ExecutorSettings.fromPlain(from.read<Object>('settings')),
      witnesses: [
        for (final address in from.read<List<Object?>>('witnesses'))
          _address(address),
      ],
      language: from.read('language'),
      noMemory: from.read('noMemory'),
      waiting: from.read('waiting'),
      paused: from.read('paused'),
      withoutLink: from.maybeCount('withoutLink') ?? 0,
    );
  }

  /// The version this app writes, and the newest it can read.
  static const int version = 1;

  /// What stands in [bytes], the ones of an `app.json`.
  static FileRead<AppBrief> read(Uint8List? bytes) =>
      readVersioned(bytes, version: version, read: AppBrief.fromPlain);

  /// How many at once, and how names are looked up.
  final ExecutorSettings settings;

  /// The addresses that tell whether the internet is there.
  final List<Uri> witnesses;

  /// The app's language, as a tag like "en" or "zh-Hant".
  final String language;

  /// The sentence of the notification that stands there when the device has too
  /// little memory free for an engine, in that language. There is no engine then
  /// to find the words, so Kotlin reads it here (plan 5C, R8).
  final String noMemory;

  /// The one that stands there after the system has ended an engine, until the
  /// next one comes.
  final String waiting;

  /// The one after "Pause" was pressed there while no engine ran.
  final String paused;

  /// How many downloads are to go on and have no link yet, as the rest of a
  /// season. The engine doesn't know them: only the app can find the links.
  final int withoutLink;

  /// The file's bytes.
  Uint8List toBytes() => versionedBytes(version, toPlain());

  @override
  Map<String, Object?> toPlain() => {
    'settings': settings.toPlain(),
    'witnesses': [for (final address in witnesses) '$address'],
    'language': language,
    'noMemory': noMemory,
    'waiting': waiting,
    'paused': paused,
    'withoutLink': withoutLink,
  };

  @override
  String toString() => 'AppBrief($language, $settings)';

  static Uri _address(Object? plain) {
    final address = plain is String ? Uri.tryParse(plain) : null;
    if (address == null ||
        !address.isScheme('https') && !address.isScheme('http') ||
        address.host.isEmpty) {
      throw const NotReadable();
    }
    return address;
  }
}
