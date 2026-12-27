import 'package:path/path.dart' as p;

const String _parts = '.parts';
const String _ending = '.part';

final RegExp _id = RegExp(r'^[a-z0-9][a-z0-9_-]{0,99}$');

/// Whether [id] can name a download of the engine, and with it a folder and a
/// file: small letters, digits, `-` and `_`. Two that differ only in the case
/// of a letter would share one folder on a Mac and on Windows.
bool isDownloadId(String id) => _id.hasMatch(id);

/// Where a part lies: in the hidden folder of the [installation], in the
/// [folder] that its film goes to.
typedef PartPlace = ({String folder, String installation, String id});

/// The folder with the parts of all installations, in the [folder] that films go
/// to.
String partsFolder(String folder, {p.Context? context}) =>
    (context ?? p.context).join(folder, _parts);

/// The path of the part at [place].
///
/// The dot keeps half films out of a gallery. The installation keeps two apps,
/// two computers and two TVs apart that use the same folder.
String partPath(PartPlace place, {p.Context? context}) => (context ?? p.context)
    .join(place.folder, _parts, place.installation, '${place.id}$_ending');

/// The place of the part [path], or null when it isn't one of a part.
PartPlace? partPlaceOf(String path, {p.Context? context}) {
  final paths = context ?? p.context;
  if (!paths.isAbsolute(path) || paths.normalize(path) != path) return null;
  final own = paths.dirname(path);
  final parts = paths.dirname(own);
  final name = paths.basename(path);
  if (paths.basename(parts) != _parts || !name.endsWith(_ending)) return null;
  final id = name.substring(0, name.length - _ending.length);
  if (!isDownloadId(id)) return null;
  return (
    folder: paths.dirname(parts),
    installation: paths.basename(own),
    id: id,
  );
}
