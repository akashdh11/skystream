import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sky_data/sky_data.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

/// The folder into which the parts of v2's unfinished downloads are moved until
/// our own engine has them (plan 5B, R19). [support] is the app's support
/// folder. On Android it lies where neither a backup nor "Clear cache" gets at
/// it, on the drive that the parts are on.
String v2PartsFolder(Directory support, {String? operatingSystem}) =>
    (operatingSystem ?? Platform.operatingSystem) == 'android'
    ? p.join(p.dirname(support.path), 'no_backup', _parts)
    : p.join(support.path, _parts);

const String _parts = 'v2_parts';

/// Where v2 saved its downloads on this system, and where the files lie that
/// say how far each came: for the import, and for the look at v2's unfinished
/// ones.
///
/// [support] is the app's support folder, and [prefs] holds the folder that a
/// person had chosen, if any: ask once v2's settings are in it. Null when the
/// settings can't be read: then that folder isn't known.
/// [operatingSystem] is this system, as [Platform.operatingSystem] names it,
/// unless a test gives another.
///
/// It never throws: a folder that the system doesn't name is left out, and the
/// others still count.
Future<V2DownloadFolders> v2DownloadFolders({
  required Directory support,
  required Preferences? prefs,
  String? operatingSystem,
}) async {
  final system = operatingSystem ?? Platform.operatingSystem;
  final chosen = prefs?.peek(PrefKeys.downloadDirectory)?.trim() ?? '';

  if (system == 'android') {
    // `/data/user/0/<application id>/files`, beside which Android keeps the
    // app's cache and its preferences.
    final data = p.dirname(support.path);
    return V2DownloadFolders(
      support: support.path,
      preferences: p.join(
        data,
        'shared_prefs',
        '${p.basename(data)}_preferences.xml',
      ),
      parts: [p.join(data, 'cache'), support.path],
      moved: v2PartsFolder(support, operatingSystem: system),
      downloads: [
        if (chosen.isNotEmpty) chosen,
        '/storage/emulated/0/Download',
      ],
      operatingSystem: system,
    );
  }

  if (system == 'ios') {
    final documents = await _pathOf(getApplicationDocumentsDirectory);
    // One of the app's own has moved with the update.
    final today = documents == null
        ? null
        : inDocumentsOfToday(chosen, documents: documents);
    return V2DownloadFolders(
      support: support.path,
      downloads: {if (chosen.isNotEmpty) today ?? chosen, ?documents}.toList(),
      documents: documents,
      operatingSystem: system,
    );
  }
  return V2DownloadFolders(
    support: support.path,
    parts: [?await _pathOf(getTemporaryDirectory)],
    downloads: [
      if (chosen.isNotEmpty) chosen,
      ?await _pathOf(getDownloadsDirectory) ??
          await _pathOf(getApplicationDocumentsDirectory),
    ],
    operatingSystem: system,
  );
}

Future<String?> _pathOf(Future<Directory?> Function() ask) async {
  try {
    return (await ask())?.path;
  } catch (error) {
    talker.warning(
      "Data: a folder of v2's downloads isn't known (${error.runtimeType})",
    );
    return null;
  }
}
