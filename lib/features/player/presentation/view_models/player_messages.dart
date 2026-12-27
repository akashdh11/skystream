import 'package:flutter/foundation.dart' show FlutterErrorDetails;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show UnplayableReason;

import '../../../../common/diagnostics/error_display.dart';
import '../../../../core/network/link_probe_service.dart'
    show resolutionLabelFor;
import '../../../../l10n/generated/app_localizations.dart';
import '../../application/player_notice.dart';
import '../../domain/clear_key.dart' show describeDrmObstacle;
import '../../domain/source_row_status.dart' show namesThatDiffer;
import '../../domain/stream_resolver.dart' show describeStreamFailure;
import 'player_panel_model.dart' show PanelTab;

/// What the viewer reads for [notice].
String describePlayerNotice(AppLocalizations l10n, PlayerNotice notice) =>
    switch (notice) {
      ReconnectingNotice() => l10n.playerReconnecting,
      WaitingForNetworkNotice() => l10n.playerWaitingForNetwork,
      SignInNotice() => l10n.wifiSignInTitle,
      SignInNotOpenedNotice() => l10n.wifiSignInNotOpened,
      PreparingTorrentNotice() => l10n.playerPreparingTorrent,
      SourceRestoredNotice() => l10n.playerSourceRestoredPrevious,
      TorrentFileNotReadyNotice() => l10n.playerTorrentFileNotReady,
      TooHeavyNotice(lighterIn: null) => l10n.playerTooHeavy,
      TooHeavyNotice(:final lighterIn?) => l10n.playerTooHeavyLighter(
        l10n.options,
        PanelTab.labelOf(lighterIn, l10n),
      ),
      LighterQualityNotice(:final height, :final tooHeavy) =>
        l10n.playerQualityLowered(
          resolutionLabelFor(height),
          resolutionLabelFor(tooHeavy),
        ),
      SlowQualityNotice(:final height, :final tooMuch) =>
        l10n.playerQualityLoweredSlow(
          resolutionLabelFor(height),
          resolutionLabelFor(tooMuch),
        ),
      SlowSourceChangedNotice(:final source, :final before) =>
        switch (namesThatDiffer(source, before)) {
          (final now, final was) => l10n.playerSourceChangedSlow(now, was),
        },
      SlowSourceNotice(:final othersIn) => l10n.playerTooSlowOffer(
        l10n.options,
        PanelTab.labelOf(othersIn, l10n),
      ),
      PlaysFromStartOnlyNotice() => l10n.playerPlaysFromStartOnly,
      MinuteMissingNotice() => l10n.playerMinuteMissing,
      SubtitlesNotLoadedNotice() => l10n.playerSubtitlesNotLoaded,
      AudioNotPlayableNotice() => l10n.playerAudioNotPlayable,
    };

/// What the viewer reads for [failure]: a clause under a source's name, or the
/// sentence of a dead end.
String describePlayerFailure(AppLocalizations l10n, PlayerFailure failure) =>
    switch (failure) {
      DrmBlockedFailure(:final obstacle) => describeDrmObstacle(l10n, obstacle),
      TorrentNotPreparedFailure() => l10n.playerReasonTorrentNotPrepared,
      NoPlayableAddressFailure() => l10n.playerReasonNoPlayableAddress,
      NoAnswerFailure() => l10n.playerReasonNoAnswer,
      NotSafeFailure() => l10n.playerReasonNotSafe,
      NeverStartedFailure() => l10n.playerReasonSourceNeverStarted,
      StoppedRespondingFailure() => l10n.playerReasonSourceStoppedResponding,
      NetworkDroppedFailure() => l10n.playerReasonNetworkDropped,
      LiveFeedDroppedFailure() => l10n.playerReasonLiveFeedDropped,
      EndedBeforePlayingFailure() => l10n.playerReasonStreamEndedBeforePlaying,
      EndedEarlyFailure() => l10n.playerReasonStreamEndedEarly,
      EngineErrorFailure(:final description) =>
        description == null
            ? l10n.playerReasonPlaybackError
            : describeErrorTextForDisplay(description),
      UnsupportedByEngineFailure(:final reason) => switch (reason) {
        UnplayableReason.clearKey ||
        UnplayableReason.clearKeyMultiKey => l10n.playerDrmUnknown,
        UnplayableReason.widevine => l10n.playerDrmWidevine,
        UnplayableReason.hls ||
        UnplayableReason.dash ||
        UnplayableReason.dashLive => l10n.playerReasonUnsupported,
        UnplayableReason.proxy => l10n.playerReasonPlaybackError,
      },
      UnsupportedSourceFailure() => l10n.playerReasonUnsupported,
      LinkGoneFailure(notRenewed: true) => l10n.playerReasonLinkNotRenewed,
      LinkGoneFailure() => l10n.playerReasonLinkGone,
      UndecodableFailure() => l10n.playerReasonUndecodable,
      NoSourcesPlayableFailure(:final total, reason: null) =>
        l10n.playerNoSourcesPlayable(total),
      NoSourcesPlayableFailure(:final total, :final reason?) =>
        l10n.playerNoSourcesPlayableWithReason(
          total,
          describePlayerFailure(l10n, reason),
        ),
      ResolutionFailure(:final error) => describeStreamFailure(l10n, error),
      UnexpectedFailure(:final error) => l10n.playerPlaybackFailed(
        describeErrorForDisplay(FlutterErrorDetails(exception: error)),
      ),
    };
