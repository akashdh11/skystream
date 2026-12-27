import 'package:path/path.dart' as p;
import 'package:sky_downloads/sky_downloads.dart';

/// The folder that the films of these tests go to.
const films = '/drive/Skystream';

/// The engine's folder of these tests.
const engine = '/app/engine';

/// This installation, as the parts' folder names it.
const installation = 'com.example.app-0123456789ab';

/// A recipe that is right, with something in every field.
Recipe recipeOf(
  String id, {
  String folder = films,
  String title = 'A title',
  String address = 'https://films.example/a?token=1',
  DateTime? added,
  bool justChosen = false,
  int? size,
  int there = 0,
}) => Recipe(
  id: id,
  added: added ?? DateTime.utc(2026, 12, 22, 14, 5, 6, 789),
  address: address,
  site: 'films.example',
  headers: const {'Referer': 'https://films.example/', 'Cookie': 'a=b'},
  homeCookies: const {'a'},
  justChosen: justChosen,
  target: p.join(folder, title, title),
  part: partPath((folder: folder, installation: installation, id: id)),
  size: size,
  there: there,
);

/// Where the engine keeps the journal of [id].
String journalPath(String id) => p.join(engine, id, 'journal.json');

/// Where the engine keeps the recipe of [id].
String recipePath(String id) => p.join(engine, id, 'recipe.json');
