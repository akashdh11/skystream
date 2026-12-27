// Task 1E-6: what the router saves of a route's extra. A player launch is saved
// as a marker only: a long series' item, with its episodes and streams, can pass
// Android's ~1 MB saved-state limit, and go_router encodes the extra on every
// navigation. So a restored /player arrives without its launch. A pushed
// title's marker is saved as one, and comes back (plan 2J).
import 'dart:convert' show jsonDecode, jsonEncode;

import 'package:flutter/services.dart' show StandardMessageCodec;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/app/router/route_extra_codec.dart';
import 'package:skystream/common/settings/settings.dart' show SettingsPlace;
import 'package:skystream/features/settings/settings.dart' show SettingsNote;

void main() {
  test('PlayerLaunch is saved as a marker only and comes back as null', () {
    const codec = AppRouteExtraCodec();
    final full = PlayerLaunch(
      item: MultimediaItem(
        title: 'Show',
        url: 'u',
        posterUrl: 'p',
        provider: 'X',
      ),
      videoUrl: 'v',
      episode: Episode(name: 'E1', url: 'e1', posterUrl: ''),
      preloadedStreams: const [StreamResult(url: 's', source: 'src')],
    );
    final saved = jsonEncode(codec.encode(full));
    expect(saved, '{"_type":"PlayerLaunch"}');
    expect(codec.decode(jsonDecode(saved)), isNull);
    expect([codec.encode('other'), codec.decode('other')], ['other', 'other']);
  });

  test('the marker is a plain map: the platform\'s message codec, which '
      'saves a restoration state, keeps it, and it comes back as null', () {
    const codec = AppRouteExtraCodec();
    const platform = StandardMessageCodec();
    final launch = PlayerLaunch(
      item: MultimediaItem(title: 'Clip', url: 'u', posterUrl: ''),
      videoUrl: 'v',
    );
    final saved = platform.decodeMessage(
      platform.encodeMessage(codec.encode(launch)),
    );
    expect(saved, isA<Map<Object?, Object?>>());
    expect(saved, <Object?, Object?>{'_type': 'PlayerLaunch'});
    expect(codec.decode(saved), isNull);
  });

  // Plan 2J (Ruling 2J-2): a pushed title's marker. go_router encodes every
  // pushed page's extra into the state it saves, which the platform's message
  // codec has to carry, so the marker is saved as a plain map and comes back
  // as the marker, which keeps a restored title a pushed one.
  test('TitlePushed round-trips; a launch is still a marker', () {
    const codec = AppRouteExtraCodec();
    const platform = StandardMessageCodec();
    final saved = platform.decodeMessage(
      platform.encodeMessage(codec.encode(const TitlePushed())),
    );
    expect(saved, <Object?, Object?>{'_type': 'TitlePushed'});
    expect(codec.decode(saved), same(const TitlePushed()));
    expect(
      jsonEncode(codec.encode(const TitlePushed())),
      '{"_type":"TitlePushed"}',
    );
    final launch = PlayerLaunch(
      item: MultimediaItem(title: 'Clip', url: 'u', posterUrl: ''),
      videoUrl: 'v',
    );
    final marker = platform.decodeMessage(
      platform.encodeMessage(codec.encode(launch)),
    );
    expect(marker, <Object?, Object?>{'_type': 'PlayerLaunch'});
    expect(codec.decode(marker), isNull);
  });

  // Plan 3B (Ruling 3B-4): a pushed grid's marker, saved and restored as a
  // title's is, so a restored grid page is a pushed one and the link redirect
  // never sees it.
  test('GridPushed is saved as a marker and comes back as itself', () {
    const codec = AppRouteExtraCodec();
    const platform = StandardMessageCodec();
    final saved = platform.decodeMessage(
      platform.encodeMessage(codec.encode(const GridPushed())),
    );
    expect(saved, <Object?, Object?>{'_type': 'GridPushed'});
    expect(codec.decode(saved), same(const GridPushed()));
    expect(
      jsonEncode(codec.encode(const GridPushed())),
      '{"_type":"GridPushed"}',
    );
  });

  test('LibraryPushed is saved as a marker and comes back as itself', () {
    const codec = AppRouteExtraCodec();
    const platform = StandardMessageCodec();
    final saved = platform.decodeMessage(
      platform.encodeMessage(codec.encode(const LibraryPushed())),
    );
    expect(saved, <Object?, Object?>{'_type': 'LibraryPushed'});
    expect(codec.decode(saved), same(const LibraryPushed()));
    expect(
      jsonEncode(codec.encode(const LibraryPushed())),
      '{"_type":"LibraryPushed"}',
    );
  });

  test('SettingsPushed is saved without its note, and comes back with one that '
      'asks for nothing', () {
    const codec = AppRouteExtraCodec();
    const platform = StandardMessageCodec();
    final place = SettingsPlace.tryParse('stremio')!;
    final pushed = SettingsPushed(SettingsNote()..leave(place, row: 'debrid'));
    final saved = platform.decodeMessage(
      platform.encodeMessage(codec.encode(pushed)),
    );
    expect(saved, <Object?, Object?>{'_type': 'SettingsPushed'});
    expect(jsonEncode(codec.encode(pushed)), '{"_type":"SettingsPushed"}');
    final back = codec.decode(saved);
    expect(back, isA<SettingsPushed>());
    final note = (back! as SettingsPushed).note;
    expect((note.isFor(place), note.takeRow(place)), (false, null));
    expect(pushed.note.takeRow(place), 'debrid');
  });

  // Plan 3B (Ruling 3B-6): a title's auto-play rides its push alone. The saved
  // state keeps the mark that the page was pushed, and drops the flag, so a
  // page brought back with the app shows the title and never plays it.
  test('TitlePushed is saved without its auto-play, so a restored title page '
      'never plays', () {
    const codec = AppRouteExtraCodec();
    const platform = StandardMessageCodec();
    expect(const TitlePushed().autoPlay, isFalse);
    for (final pushed in [
      const TitlePushed(autoPlay: true),
      const TitlePushed(),
    ]) {
      final reason = 'autoPlay: ${pushed.autoPlay}';
      final saved = platform.decodeMessage(
        platform.encodeMessage(codec.encode(pushed)),
      );
      expect(saved, <Object?, Object?>{'_type': 'TitlePushed'}, reason: reason);
      expect(
        jsonEncode(codec.encode(pushed)),
        '{"_type":"TitlePushed"}',
        reason: reason,
      );
      expect(
        codec.decode(saved),
        isA<TitlePushed>().having((m) => m.autoPlay, 'autoPlay', isFalse),
        reason: reason,
      );
    }
  });

  test('nothing, and any other value or marker, passes through as it is', () {
    const codec = AppRouteExtraCodec();
    const other = <Object?, Object?>{'_type': 'Other'};
    for (final extra in [
      null,
      7,
      true,
      'text',
      const ['a', 1],
      other,
    ]) {
      expect(codec.encode(extra), extra);
      expect(codec.decode(extra), extra);
    }
  });
}
