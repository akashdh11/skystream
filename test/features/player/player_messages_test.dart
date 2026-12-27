import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart'
    show CallScope, ExtensionTimedOut;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show UnplayableReason;
import 'package:skystream/common/extensions/failure_reason.dart'
    show extensionProblemOf;
import 'package:skystream/common/l10n/extension_failure_text.dart'
    show extensionProblemText;
import 'package:skystream/features/player/application/panel_data.dart'
    show PlayerPanelTab;
import 'package:skystream/features/player/application/player_notice.dart';
import 'package:skystream/features/player/data/registry/base_provider.dart';
import 'package:skystream/features/player/data/registry/extension_manager.dart';
import 'package:skystream/features/player/domain/clear_key.dart'
    show DrmObstacle, describeDrmObstacle;
import 'package:skystream/features/player/domain/stream_resolver.dart'
    show
        StreamResolutionException,
        StreamResolutionFailure,
        describeStreamFailure;
import 'package:skystream/features/player/presentation/view_models/player_messages.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import 'support/engine_driver.dart';
import 'support/player_finders.dart';
import 'vlc_screen_harness.dart';

/// An extension that answers, with no links.
class _NoLinks extends SkyStreamProvider {
  @override
  Future<List<StreamResult>> loadStreams(
    String url, {
    required CallScope scope,
  }) async => const [];

  @override
  String get packageName => 'no.links';
  @override
  String get name => 'No Links';
  @override
  String? get checkSource => null;
}

/// The player's notices and failures: what the viewer reads, and the English
/// the logs keep.
void main() {
  late AppLocalizations l10n;

  setUpAll(() async {
    l10n = await AppLocalizations.delegate.load(const Locale('en'));
  });

  test('every failure reads exactly as the screen wrote it', () {
    String said(PlayerFailure failure) => describePlayerFailure(l10n, failure);

    expect(said(const NoAnswerFailure()), l10n.playerReasonNoAnswer);
    expect(
      said(const NeverStartedFailure()),
      l10n.playerReasonSourceNeverStarted,
    );
    expect(
      said(const StoppedRespondingFailure()),
      l10n.playerReasonSourceStoppedResponding,
    );
    expect(
      said(const NetworkDroppedFailure()),
      l10n.playerReasonNetworkDropped,
    );
    expect(
      said(const LiveFeedDroppedFailure()),
      l10n.playerReasonLiveFeedDropped,
    );
    expect(
      said(const EndedBeforePlayingFailure()),
      l10n.playerReasonStreamEndedBeforePlaying,
    );
    expect(said(const EndedEarlyFailure()), l10n.playerReasonStreamEndedEarly);
    expect(
      said(const EndedEarlyFailure('The file breaks off')),
      l10n.playerReasonStreamEndedEarly,
    );
    expect(
      said(const TorrentNotPreparedFailure()),
      l10n.playerReasonTorrentNotPrepared,
    );
    expect(
      said(const NoPlayableAddressFailure()),
      l10n.playerReasonNoPlayableAddress,
    );
    expect(
      said(const EngineErrorFailure(null)),
      l10n.playerReasonPlaybackError,
    );
    expect(
      said(const EngineErrorFailure('')),
      l10n.playerReasonPlaybackError,
      reason: 'no words are no reason',
    );
    expect(
      said(const EngineErrorFailure('could not open the file')),
      'could not open the file',
    );
    expect(
      said(const EngineErrorFailure.ofThePort('HTTP 503')),
      l10n.playerReasonPlaybackError,
      reason: 'an engine of the port writes for the log, not for the viewer',
    );
    expect(
      said(const NoSourcesPlayableFailure(3)),
      l10n.playerNoSourcesPlayable(3),
    );
    expect(
      said(const NoSourcesPlayableFailure(2, reason: NoAnswerFailure())),
      l10n.playerNoSourcesPlayableWithReason(2, l10n.playerReasonNoAnswer),
    );
    expect(
      said(const UnexpectedFailure('boom')),
      l10n.playerPlaybackFailed('boom'),
    );
    for (final obstacle in DrmObstacle.values) {
      expect(
        said(DrmBlockedFailure(obstacle)),
        describeDrmObstacle(l10n, obstacle),
      );
    }
    for (final failure in StreamResolutionFailure.values) {
      final error = StreamResolutionException(failure, detail: 'HTTP 500');
      expect(
        said(ResolutionFailure(error)),
        describeStreamFailure(l10n, error),
      );
    }
  });

  test('of what somebody else wrote of an error the viewer reads the '
      'beginning, without its keys', () {
    final long = 'token=abcdef0123456789 ${'It went wrong.\n' * 200}';
    for (final failure in [UnexpectedFailure(long), EngineErrorFailure(long)]) {
      final said = describePlayerFailure(l10n, failure);
      expect(said, contains('It went wrong. It went'), reason: '$failure');
      expect(said, isNot(contains('abcdef')));
      expect(said.length, lessThan(300));
    }
  });

  test('of an extension that gave no sources the viewer reads why, in their '
      "language, and never the extension's own error", () {
    const id = ExtensionId(ExtensionSystem.skystream, 'example');
    for (final (Object error, String why) in [
      (const ExtensionTimedOut(id, Duration(seconds: 90)), 'too long'),
      (const FormatException('Unexpected end of JSON input'), 'went wrong'),
    ]) {
      for (final language in ['en', 'hi', 'ar']) {
        final words = lookupAppLocalizations(Locale(language));
        final problem = extensionProblemOf(error);
        final said = describeStreamFailure(
          words,
          StreamResolutionException(
            StreamResolutionFailure.loadFailed,
            problem: problem,
            detail: '$error',
          ),
        );
        expect(
          said,
          words.playerCouldNotLoadSources(extensionProblemText(words, problem)),
        );
        expect(said, isNot(contains('$error')));
        if (language == 'en') expect(said, contains(why));
      }
    }
  });

  test('a protected source is called a source in every language, since it may '
      'be a film as well as a channel', () {
    for (final (language, source, channel) in const [
      ('en', 'source', 'channel'),
      ('hi', 'स्रोत', 'चैनल'),
      ('kn', 'ಮೂಲ', 'ಚಾನೆಲ್'),
    ]) {
      final words = lookupAppLocalizations(Locale(language));
      for (final obstacle in DrmObstacle.values) {
        final said = describeDrmObstacle(words, obstacle);
        expect(said, contains(source), reason: '$language, ${obstacle.name}');
        expect(said, isNot(contains(channel)), reason: language);
      }
    }
  });

  test('what an engine cannot play is said as what it is', () {
    final said = {
      for (final reason in UnplayableReason.values)
        reason: describePlayerFailure(l10n, UnsupportedByEngineFailure(reason)),
    };

    expect(said, {
      UnplayableReason.hls: l10n.playerReasonUnsupported,
      UnplayableReason.dash: l10n.playerReasonUnsupported,
      UnplayableReason.dashLive: l10n.playerReasonUnsupported,
      UnplayableReason.clearKey: l10n.playerDrmUnknown,
      UnplayableReason.clearKeyMultiKey: l10n.playerDrmUnknown,
      UnplayableReason.widevine: l10n.playerDrmWidevine,
      UnplayableReason.proxy: l10n.playerReasonPlaybackError,
    });
    expect(
      describePlayerFailure(l10n, const UnsupportedSourceFailure('rtmp')),
      l10n.playerReasonUnsupported,
      reason: "the engine's words are for the log",
    );
    expect(
      describePlayerFailure(l10n, const LinkGoneFailure('HTTP 403')),
      l10n.playerReasonLinkGone,
    );
    expect(
      describePlayerFailure(l10n, const NotSafeFailure()),
      l10n.playerReasonNotSafe,
    );
    expect(
      describePlayerFailure(
        l10n,
        const LinkGoneFailure('HTTP 403', notRenewed: true),
      ),
      l10n.playerReasonLinkNotRenewed,
    );
    expect(
      describePlayerFailure(l10n, const UndecodableFailure('video/wvc1')),
      l10n.playerReasonUndecodable,
      reason: 'so somebody knows that another player could do it',
    );
  });

  test('the QoE log and recovery carry the same English text as before', () {
    expect(const NoAnswerFailure().code, 'no answer from the link');
    expect(const NotSafeFailure().code, 'certificate not trusted');
    expect(const NeverStartedFailure().code, 'the source never started');
    expect(
      const StoppedRespondingFailure().code,
      'the source stopped responding',
    );
    expect(const NetworkDroppedFailure().code, 'the network dropped');
    expect(const LiveFeedDroppedFailure().code, 'live feed dropped repeatedly');
    expect(
      const EndedBeforePlayingFailure().code,
      'stream ended before it played',
    );
    for (final said in const [EndedEarlyFailure(), EndedEarlyFailure('')]) {
      expect(said.code, 'stream ended before its duration');
    }
    expect(const EndedEarlyFailure('cut off').code, 'cut off');
    expect(
      const TorrentNotPreparedFailure().code,
      'torrent could not be prepared',
    );
    expect(
      const NoPlayableAddressFailure().code,
      'source has no playable address',
    );
    expect(const EngineErrorFailure(null).code, 'playback error');
    expect(
      const EngineErrorFailure('the engine said so').code,
      'the engine said so',
    );
    expect(const EngineErrorFailure.ofThePort('HTTP 503').code, 'HTTP 503');
    expect(const EngineErrorFailure.ofThePort('').code, 'playback error');
    expect(const UnexpectedFailure('boom').code, 'Playback failed: boom');

    expect(const DrmBlockedFailure(DrmObstacle.widevine).code, 'DRM');
    expect(
      const DrmBlockedFailure(DrmObstacle.licenceServer, 'no licence').code,
      'DRM: no licence',
    );
    expect(
      const ResolutionFailure(
        StreamResolutionException(
          StreamResolutionFailure.loadFailed,
          detail: 'HTTP 500',
        ),
      ).code,
      'Could not load sources: HTTP 500',
    );
    expect(
      const UnsupportedByEngineFailure(UnplayableReason.dashLive).code,
      'unsupported: dashLive',
    );
    expect(const UnsupportedSourceFailure('rtmp').code, 'unsupported: rtmp');
    expect(const UnsupportedSourceFailure('').code, 'unsupported');
    expect(const LinkGoneFailure('HTTP 403').code, 'link gone: HTTP 403');
    expect(const LinkGoneFailure('').code, 'link gone');
    expect(
      const LinkGoneFailure('HTTP 403', notRenewed: true).code,
      'link gone, no new one: HTTP 403',
    );
    expect(
      const UndecodableFailure('video/wvc1').code,
      'not decodable: video/wvc1',
    );
    expect(const UndecodableFailure('').code, 'not decodable');
  });

  test('a dead end is logged in the words the English viewer reads', () {
    for (final failure in const [
      NoSourcesPlayableFailure(1),
      NoSourcesPlayableFailure(3),
      NoSourcesPlayableFailure(1, reason: NoAnswerFailure()),
      NoSourcesPlayableFailure(
        3,
        reason: EngineErrorFailure('the engine said so'),
      ),
    ]) {
      expect(failure.code, describePlayerFailure(l10n, failure));
    }
    expect(
      const NoSourcesPlayableFailure(1, reason: NoAnswerFailure()).code,
      'The only source would not play – no answer from the link',
    );
  });

  test('notices read as before', () {
    String said(PlayerNotice notice) => describePlayerNotice(l10n, notice);

    expect(said(const ReconnectingNotice()), l10n.playerReconnecting);
    expect(said(const WaitingForNetworkNotice()), l10n.playerWaitingForNetwork);
    expect(said(const SignInNotice()), l10n.wifiSignInTitle);
    expect(said(const SignInNotOpenedNotice()), l10n.wifiSignInNotOpened);
    expect(said(const PreparingTorrentNotice()), l10n.playerPreparingTorrent);
    expect(
      said(const SourceRestoredNotice()),
      l10n.playerSourceRestoredPrevious,
    );
    expect(
      said(const TorrentFileNotReadyNotice()),
      l10n.playerTorrentFileNotReady,
    );
    expect(said(const TooHeavyNotice(null)), l10n.playerTooHeavy);
    expect(
      said(const TooHeavyNotice(PlayerPanelTab.quality)),
      l10n.playerTooHeavyLighter(l10n.options, l10n.playerQuality),
    );
    expect(
      said(const TooHeavyNotice(PlayerPanelTab.sources)),
      l10n.playerTooHeavyLighter(l10n.options, l10n.sources),
    );
    expect(
      said(const LighterQualityNotice(1080, tooHeavy: 2160)),
      l10n.playerQualityLowered('1080p', '4K'),
    );
    expect(
      said(const SlowQualityNotice(720, tooMuch: 1080)),
      l10n.playerQualityLoweredSlow('720p', '1080p'),
    );
    StreamResult link(String provider) => StreamResult(
      url: 'https://site.test/film.mp4',
      source: '1080p',
      providerName: provider,
    );
    expect(
      said(SlowSourceChangedNotice(link('Cedar'), before: link('Maple'))),
      l10n.playerSourceChangedSlow('Cedar', 'Maple'),
    );
    expect(
      said(const SlowSourceNotice(PlayerPanelTab.sources)),
      l10n.playerTooSlowOffer(l10n.options, l10n.sources),
    );
    expect(
      said(const SlowSourceNotice(PlayerPanelTab.quality)),
      l10n.playerTooSlowOffer(l10n.options, l10n.playerQuality),
    );
    expect(
      said(const PlaysFromStartOnlyNotice()),
      l10n.playerPlaysFromStartOnly,
    );
    expect(said(const MinuteMissingNotice()), l10n.playerMinuteMissing);
    expect(
      said(const SubtitlesNotLoadedNotice()),
      l10n.playerSubtitlesNotLoaded,
    );
    expect(said(const AudioNotPlayableNotice()), l10n.playerAudioNotPlayable);
  });

  test('a toast passes, a status line stays until it is taken down', () {
    expect(const SourceRestoredNotice().transient, isTrue);
    expect(const TorrentFileNotReadyNotice().transient, isTrue);
    expect(const TooHeavyNotice(null).transient, isTrue);
    expect(const LighterQualityNotice(1080, tooHeavy: 2160).transient, isTrue);
    expect(const SlowQualityNotice(720, tooMuch: 1080).transient, isTrue);
    expect(const SlowSourceNotice(PlayerPanelTab.sources).transient, isTrue);
    expect(const PlaysFromStartOnlyNotice().transient, isTrue);
    expect(const MinuteMissingNotice().transient, isTrue);
    expect(const SubtitlesNotLoadedNotice().transient, isTrue);
    expect(const AudioNotPlayableNotice().transient, isTrue);
    expect(const SignInNotOpenedNotice().transient, isTrue);
    for (final line in const [
      ReconnectingNotice(),
      WaitingForNetworkNotice(),
      SignInNotice(),
      PreparingTorrentNotice(),
    ]) {
      expect(line.transient, isFalse, reason: '$line');
    }
  });

  test('two of a kind are equal when they say the same', () {
    // Built at run time: two const ones are one object, equal by identity.
    PlayerFailure noSources(int total, String? film) =>
        NoSourcesPlayableFailure(total, reason: EngineErrorFailure(film));
    PlayerFailure notResolved(String? detail) => ResolutionFailure(
      StreamResolutionException(
        StreamResolutionFailure.loadFailed,
        detail: detail,
      ),
    );

    expect(noSources(2, 'a'), noSources(2, 'a'));
    expect(noSources(2, 'a').hashCode, noSources(2, 'a').hashCode);
    expect(noSources(2, 'a'), isNot(noSources(3, 'a')));
    expect(noSources(2, 'a'), isNot(noSources(2, 'b')));
    expect(notResolved('a'), notResolved('a'));
    expect(notResolved('a').hashCode, notResolved('a').hashCode);
    expect(notResolved('a'), isNot(notResolved('b')));
    // The same words from two causes are still two failures.
    expect(
      const EngineErrorFailure(null),
      isNot(const EngineErrorFailure('playback error')),
    );
    expect(const NoAnswerFailure(), isNot(const NeverStartedFailure()));

    expect(const ReconnectingNotice(), isNot(const PreparingTorrentNotice()));
    // ignore: prefer_const_constructors
    expect(ReconnectingNotice(), ReconnectingNotice());
  });

  // The two the other screen tests don't reach.
  onEveryEngine(() {
    setUp(installEngineMocks);
    tearDown(removeEngineMocks);

    testWidgets(
      'a pick that will not play puts back the source before it, and '
      'a toast says so',
      variant: texturePlatform,
      (tester) async {
        String opened() => engineOpens().last.url;
        await pumpPlayer(
          tester,
          preloadedStreams: const <StreamResult>[
            StreamResult(url: 'https://a.test/film.mp4', source: 'Alpha'),
            StreamResult(url: 'https://b.test/film.mp4', source: 'Beta'),
          ],
        );
        await sendFirstFrame(tester);

        await revealPlayerControls(tester);
        await tester.tap(playerButton(PlayerStop.options));
        await settle(tester);
        await tester.tap(find.text(l10n.sources));
        await settle(tester);
        await tester.tap(panelText('Beta'));
        await settle(tester);
        expect(opened(), 'https://b.test/film.mp4');

        await sendEvent(tester, snapshot(state: 'error'));
        await settle(tester);

        expect(opened(), 'https://a.test/film.mp4');
        expect(find.text(l10n.playerSourceRestoredPrevious), findsOneWidget);

        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'a title without links says why nothing plays',
      variant: texturePlatform,
      (tester) async {
        await pumpPlayer(
          tester,
          item: MultimediaItem(
            title: 'Film',
            url: 'https://a.test/film',
            posterUrl: '',
          ),
          videoUrl: 'https://a.test/film',
          overrides: [activeProviderProvider.overrideWithValue(_NoLinks())],
        );

        expect(find.text(l10n.playerNoStreamsFound), findsOneWidget);

        await tester.pumpWidget(const SizedBox());
      },
    );
  });
}
