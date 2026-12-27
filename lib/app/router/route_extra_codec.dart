import 'dart:convert' show Codec, Converter;

import 'package:sky_core/sky_core.dart' show PlayerLaunch;
import 'package:skystream/features/settings/settings.dart' show SettingsNote;

/// The extra of a title page that was pushed: what tells the router's redirect
/// a pushed `/title` from a link or a stray `go` to one (Ruling 2J-2).
///
/// `AppNavigator.openTitle` pushes a title with it, and so does the redirect,
/// after the frame, for a link's title. A `/title` reached without it is sent
/// to the Default Home Screen tab, and its title is pushed over that tab.
final class TitlePushed {
  const TitlePushed({this.autoPlay = false});

  /// Whether the page was opened to play the title at once, as a hero's Play
  /// opens it (Ruling 3B-6). It rides the push alone: the saved state drops it
  /// ([AppRouteExtraCodec]), so a page brought back with the app has it false,
  /// and the redirect's push for a link never sets it. The page takes it up once
  /// (`TitleAutoPlay`).
  final bool autoPlay;
}

/// The extra of a grid page that was pushed: what tells the router's redirect
/// a pushed `<tab>/grid` from a link or a stray `go` to one (Ruling 3B-4).
///
/// `AppNavigator.openGrid` pushes a grid with it. A grid location reached
/// without it lands on its tab's root, with nothing pushed
/// (`gridLinkRedirect`).
final class GridPushed {
  const GridPushed();
}

/// The extra of a page of Settings that was pushed over a title page: what tells
/// the router's redirect a pushed one from a link or a stray `go` to one.
///
/// `AppNavigator.openSettings` pushes a page with it, and so does each such page
/// for the next one. A location reached without it is the same page in the
/// Settings tab.
final class SettingsPushed {
  /// The mark of a page that [note] is left for.
  SettingsPushed([SettingsNote? note]) : note = note ?? SettingsNote();

  /// What is left for this page, and where it is scrolled to. Each page has its
  /// own, which goes with it, and the Settings tab's stays as it is.
  final SettingsNote note;
}

/// The extra of Library as it was pushed over a title page: what tells the
/// router's redirect a pushed one from a link or a stray `go` to one
/// (`libraryOverTitleRedirect`). `AppNavigator.openLibrary` pushes it.
final class LibraryPushed {
  const LibraryPushed();
}

/// What the router saves of a route's `extra`: a [PlayerLaunch] is saved as a
/// marker and nothing else, and the marker comes back as null; a [TitlePushed]
/// is saved as a marker without its auto-play, and comes back as a
/// [TitlePushed] that does not play; a [GridPushed] is saved as a marker, and
/// comes back as itself; a [SettingsPushed] is saved as a marker without its
/// note, and comes back with an empty one; a [LibraryPushed] is saved as a marker,
/// and comes back as itself. Every other extra passes through as it is.
///
/// go_router encodes the extra of the current location and of every pushed
/// page whenever it navigates, to save it with the rest of the app's state,
/// which the platform's message codec carries, so it takes plain values only.
///
/// A launch holds a title with all its episodes and, from a source list, its
/// streams, so for a long series it can pass the ~1 MB that Android allows a
/// saved state, and it is encoded on every navigation for nothing. The launch
/// has no JSON form either (it is compared by identity). So the saved state
/// carries `{'_type': 'PlayerLaunch'}`, and a restored `/player` arrives with
/// no launch: `PlayerRouteHost` builds no player for it, and leaves, back to
/// the page under it when the router has one, else to the Default Home Screen
/// tab.
///
/// A title page carries its target in its location, and its extra is only the
/// mark that it was pushed, with whether it was opened to play. The saved
/// state carries `{'_type': 'TitlePushed'}` for it, and a restored title page
/// has the mark again: it is a pushed page to anything that reads its extra
/// later, as it was before. The auto-play is not saved: a page that the app
/// brings back after the system stopped it shows its title and never starts
/// playing on its own (Ruling 3B-6).
///
/// A grid page carries its target in its location too. The saved state carries
/// `{'_type': 'GridPushed'}` for it, and a restored grid page has its mark
/// again.
///
/// So does a page of Settings over a title, with `{'_type': 'SettingsPushed'}`.
/// Its note asks for something once, as the page opens, and isn't saved. And so
/// does Library over a title, with `{'_type': 'LibraryPushed'}`: it comes back on
/// the tab that it was opened on.
///
/// The app passes no other extra, so a plain value, or none, is all that the
/// pass-through has to carry.
class AppRouteExtraCodec extends Codec<Object?, Object?> {
  const AppRouteExtraCodec();

  @override
  Converter<Object?, Object?> get encoder => const _Encoder();

  @override
  Converter<Object?, Object?> get decoder => const _Decoder();
}

/// The key of a marker, and the values that stand for a [PlayerLaunch], for
/// [TitlePushed], for [GridPushed], for [SettingsPushed] and for [LibraryPushed].
const String _typeKey = '_type';
const String _launchType = 'PlayerLaunch';
const String _titlePushedType = 'TitlePushed';
const String _gridPushedType = 'GridPushed';
const String _settingsPushedType = 'SettingsPushed';
const String _libraryPushedType = 'LibraryPushed';

class _Encoder extends Converter<Object?, Object?> {
  const _Encoder();

  @override
  Object? convert(Object? input) => switch (input) {
    PlayerLaunch() => const {_typeKey: _launchType},
    TitlePushed() => const {_typeKey: _titlePushedType},
    GridPushed() => const {_typeKey: _gridPushedType},
    SettingsPushed() => const {_typeKey: _settingsPushedType},
    LibraryPushed() => const {_typeKey: _libraryPushedType},
    _ => input,
  };
}

class _Decoder extends Converter<Object?, Object?> {
  const _Decoder();

  @override
  Object? convert(Object? input) => switch (input) {
    Map<Object?, Object?>() when input[_typeKey] == _launchType => null,
    Map<Object?, Object?>() when input[_typeKey] == _titlePushedType =>
      const TitlePushed(),
    Map<Object?, Object?>() when input[_typeKey] == _gridPushedType =>
      const GridPushed(),
    Map<Object?, Object?>() when input[_typeKey] == _settingsPushedType =>
      SettingsPushed(),
    Map<Object?, Object?>() when input[_typeKey] == _libraryPushedType =>
      const LibraryPushed(),
    _ => input,
  };
}
