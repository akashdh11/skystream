/// Whether an extension says of itself that it brings adult titles (plan 7B,
/// Task 1), so that the app never opens Home with it by itself.
library;

/// The names, in lower case, under which an extension's manifest, a
/// repository's listing and a CloudStream provider keep their types.
const _typeKeys = {'categories', 'types', 'tvtypes'};

/// The words, in lower case, that mean adult titles: CloudStream's `NSFW`, and
/// what SkyStream's authors write for it.
const _adultWords = {'nsfw', 'adult', 'adults', '18+', 'xxx', 'porn', 'hentai'};

/// The names, in lower case, of a flag that says it with a yes.
const _adultFlags = {'isadult', 'adult', 'nsfw', 'isnsfw'};

/// What stands between the types of one text: `Movies, NSFW`.
final _between = RegExp('[,;/|]');

/// Whether [said], an extension's own JSON, names an adult type, alone or beside
/// others: under any of the names types are kept by, at any depth, since a
/// CloudStream extension's details hold each of its providers with its types. A
/// flag with a yes counts too: `"isAdult": true`.
///
/// It is the extension's text, so any part can hold anything; nothing throws. A
/// word's case and the spaces round it don't count, and only whole words do.
bool saysAdult(Object? said) => switch (said) {
  final Map<Object?, Object?> map => map.entries.any(
    (it) =>
        _isTypes(it.key) && isAdultType(it.value) ||
        it.value == true && _isFlag(it.key) ||
        saysAdult(it.value),
  ),
  final List<Object?> list => list.any(saysAdult),
  _ => false,
};

/// Whether [types], a list of them, one alone or several in one text, holds an
/// adult type.
bool isAdultType(Object? types) => switch (types) {
  final String text =>
    text
        .split(_between)
        .any((type) => _adultWords.contains(type.trim().toLowerCase())),
  final List<Object?> list => list.any(isAdultType),
  _ => false,
};

bool _isTypes(Object? key) =>
    key is String && _typeKeys.contains(key.toLowerCase());

bool _isFlag(Object? key) =>
    key is String && _adultFlags.contains(key.toLowerCase());
