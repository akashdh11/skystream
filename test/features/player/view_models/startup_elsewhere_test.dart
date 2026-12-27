// Which link another maker's player is offered, and what there is to know before
// it gets it.
import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/common/playback/external_call.dart';
import 'package:skystream/features/player/application/player_notice.dart';
import 'package:skystream/features/player/presentation/view_models/startup_elsewhere.dart';
import 'package:skystream/features/player/presentation/view_models/startup_model.dart'
    show StartupRefusal;

const _unsupported = UnsupportedSourceFailure('no extractor');
const _dead = NoAnswerFailure();
const _link = 'https://cdn.test/film.mkv';

Elsewhere? _for(
  ExternalVideo video, {
  String? chosen = 'vlc',
  TargetPlatform platform = TargetPlatform.android,
  Map<String, String>? sent,
  StartupRefusal? refused,
}) => elsewhereFor(
  video,
  chosen: chosen,
  platform: platform,
  sent: sent ?? video.headers,
  refused: refused,
);

/// [here] is a file that the player itself has the torrent server for.
int? _rowOf(
  Map<int, PlayerFailure> failures,
  List<StreamResult> links, {
  StreamResult? here,
}) => rowForElsewhere(
  failures,
  links: links,
  endsWithPlayer: (link) => link == here,
);

void main() {
  group('the link that is worth it', () {
    final links = [
      for (var i = 0; i < 5; i++)
        StreamResult(url: 'https://cdn.test/$i.mkv', source: '$i'),
    ];
    for (final (name, failures, row)
        in <(String, Map<int, PlayerFailure>, int?)>[
          ('none has failed', {}, null),
          ('only dead ones', {0: _dead, 1: _dead}, null),
          ('one that this engine can’t play', {0: _unsupported}, 0),
          ('the last of two such', {0: _unsupported, 1: _unsupported}, 1),
          ('one before a dead one', {0: _unsupported, 1: _dead}, 0),
          // They go by when they failed, not by their place in the list.
          ('the one that failed last', {4: _unsupported, 2: _unsupported}, 2),
        ]) {
      test(name, () => expect(_rowOf(failures, links), row));
    }

    test('not one that goes through its extension at every request', () {
      final through = links[1].copyWith(interceptorHandle: 'live:7');
      int? row(Map<int, PlayerFailure> failures) =>
          _rowOf(failures, [links[0], through, ...links.skip(2)]);
      expect(row({1: _unsupported}), isNull);
      expect(row({0: _unsupported, 1: _unsupported}), 0);
    });

    test('not one that is protected, which gets no key there', () {
      for (final protected in [
        links[1].copyWith(drmKind: DrmKind.clearKey),
        links[1].copyWith(licenseUrl: 'https://licence.test/ask'),
        links[1].copyWith(drmKid: 'made-up'),
      ]) {
        int? row(Map<int, PlayerFailure> failures) =>
            _rowOf(failures, [links[0], protected, ...links.skip(2)]);
        expect(row({1: _unsupported}), isNull);
        expect(row({0: _unsupported, 1: _unsupported}), 0);
      }
    });

    test('not one that is gone with the player', () {
      int? row(Map<int, PlayerFailure> failures) =>
          _rowOf(failures, links, here: links[1]);
      expect(row({1: _unsupported}), isNull);
      expect(row({0: _unsupported, 1: _unsupported}), 0);
    });
  });

  group('what may leave the app', () {
    for (final link in [
      'https://a.test/x',
      'HTTP://a.test/x',
      'rtmp://a.test/live',
      'rtsp://a.test/live',
      'rtp://239.0.0.1:1234',
      'mms://a.test/live',
      'ftp://a.test/x.mkv',
    ]) {
      test(link, () => expect(isAddressForElsewhere(link), isTrue));
    }
    for (final link in [
      '',
      '/data/user/0/app/databases/app.db',
      r'C:\Users\me\secret.txt',
      'file:///sdcard/private.mkv',
      'content://com.app.files/1',
      'intent://a.test#Intent;end',
      'javascript:alert(1)',
      'magnet:?xt=urn:btih:08ad',
      '--sout=https://a.test/x',
      // Only the beginning counts.
      '/sdcard/https://a.test/x',
    ]) {
      test('not “$link”', () => expect(isAddressForElsewhere(link), isFalse));
    }
  });

  group('the player', () {
    test('is the one that the settings name', () {
      final to = _for(const ExternalVideo(address: _link, title: 'Film'))!;
      expect(to.player.id, 'vlc');
      expect(to.player.name, 'VLC');
      expect(to.player.preferred, isTrue);
      expect(
        to.call,
        isA<AndroidIntentCall>().having((call) => call.address, 'link', _link),
      );
    });

    test('is none where none is named, or it doesn’t exist here', () {
      const video = ExternalVideo(address: _link);
      expect(_for(video, chosen: null), isNull);
      expect(_for(video, chosen: 'gone since'), isNull);
      expect(
        _for(video, chosen: 'mx_player', platform: TargetPlatform.macOS),
        isNull,
      );
    });

    test('is none for an address that it can’t take', () {
      expect(_for(const ExternalVideo(address: 'nothing')), isNull);
    });

    test('says what of the headers gets lost', () {
      const video = ExternalVideo(
        address: _link,
        headers: {'Referer': 'https://a.test/', 'User-Agent': 'x'},
      );
      expect(_for(video)!.player.lostHeaders, isNotEmpty);
      expect(_for(video, chosen: 'mx_player')!.player.lostHeaders, isEmpty);
    });

    test('never gets what a passed check adds, and that is said', () {
      final to = _for(
        const ExternalVideo(address: _link, headers: {'user-agent': 'x'}),
        chosen: 'mx_player',
        sent: {'User-Agent': 'the browser', 'Cookie': 'cf_clearance=1'},
      )!;
      expect(to.player.lostHeaders, ['User-Agent', 'Cookie']);
      expect(
        '${(to.call as AndroidIntentCall).extras}',
        isNot(contains('cf_')),
      );
      expect(
        '${(to.call as AndroidIntentCall).extras}',
        isNot(contains('browser')),
      );
    });

    test('goes on where the viewer was, or says that it doesn’t', () {
      const later = ExternalVideo(address: _link, at: Duration(minutes: 5));
      expect(_for(later)!.player.goesOn, isTrue);
      expect(
        _for(later, platform: TargetPlatform.macOS)!.player.goesOn,
        isFalse,
      );
      // From the beginning there is nothing to lose.
      expect(
        _for(
          const ExternalVideo(address: _link),
          platform: TargetPlatform.macOS,
        )!.player.goesOn,
        isTrue,
      );
    });

    test('keeps that it didn’t open', () {
      expect(
        _for(
          const ExternalVideo(address: _link),
          refused: StartupRefusal.notInstalled,
        )!.player.refused,
        StartupRefusal.notInstalled,
      );
    });
  });
}
