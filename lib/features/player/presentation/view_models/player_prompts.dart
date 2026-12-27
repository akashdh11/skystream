import 'dart:ui' show TextDirection;

import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:intl/intl.dart' show Bidi;
import 'package:material_ui/material_ui.dart' show IconData, Icons;
import 'package:sky_core/sky_core.dart';

import '../../../../common/l10n/own_direction.dart' show keptInOwnDirection;
import '../../../../l10n/generated/app_localizations.dart';
import '../../../skip/skip.dart' show SkipType;
import '../../application/player_view_state.dart';
import '../../domain/playback_value.dart';
import '../../domain/skip_segments.dart';
import 'player_clock.dart' show clockText;
import 'player_labels.dart';
import 'player_metrics.dart' show DeviceClass;
import 'player_stops.dart' show PlayerStop;

/// What the player asks over a film. There is never more than one: what the end
/// brings goes first, then the sign-in of the Wi-Fi, then the next episode, then
/// what can be skipped.
@immutable
sealed class PlayerPrompt {
  const PlayerPrompt();

  /// What to ask just now, or null for nothing.
  ///
  /// [next] is the episode that follows, whether it is offered yet or not.
  /// [covered] is true while the viewer can't answer: the screen is locked, or a
  /// panel is over it. [playsNext] is the viewer's "Play next episode".
  static PlayerPrompt? of(
    PlayerViewState view,
    PlaybackValue value, {
    required AppLocalizations l10n,
    required Episode? next,
    bool covered = false,
    bool playsNext = true,
  }) {
    if (covered ||
        view.appInPip ||
        !view.pictureUp ||
        view.stage != PlayerStage.playing) {
      return null;
    }
    if (view.ended case final kind?) {
      return EndedPrompt._of(
        view,
        l10n,
        next: kind == EndedKind.declinedNext ? next : null,
        goesOn: kind == EndedKind.episodeFinished,
      );
    }
    // Without it neither the film nor the next one goes on.
    if (view.signInWanted) return SignInPrompt(l10n.wifiSignInOpen);
    if (view.upNext case final offered?) {
      return UpNextPrompt._of(view, l10n, offered, counts: playsNext);
    }
    return SkipPrompt._of(view, value, l10n, next: next);
  }

  /// What a screen reader says as it comes.
  String spoken(AppLocalizations l10n);

  /// The buttons of its card, as they are read. The first is what most will want,
  /// and stands out. Empty for the chip, which is one itself.
  List<PlayerStop> get answers => const [];

  /// What the button for [answer] says.
  String label(PlayerStop answer, AppLocalizations l10n) =>
      throw ArgumentError.value(answer, 'answer', 'Not one of $answers');

  /// Whether the first of [answers] has the focus as the card comes up.
  bool takesFocus(DeviceClass device) => false;

  /// Whether this is what [before] asked already, with more known of it or less
  /// time left.
  bool goesOnFrom(PlayerPrompt? before) => before?.runtimeType == runtimeType;

  List<Object?> get _fields;

  @override
  bool operator ==(Object other) =>
      other is PlayerPrompt &&
      other.runtimeType == runtimeType &&
      listEquals(other._fields, _fields);

  @override
  int get hashCode => Object.hash(runtimeType, Object.hashAll(_fields));

  @override
  String toString() => '$runtimeType$_fields';
}

/// The film is over, and nothing starts by itself.
final class EndedPrompt extends PlayerPrompt {
  const EndedPrompt({required this.said, this.above, this.next});

  factory EndedPrompt._of(
    PlayerViewState view,
    AppLocalizations l10n, {
    required Episode? next,
    required bool goesOn,
  }) {
    final PlayerViewState(:item, :episode, :torrentFileLabel) = view;
    // With an episode to come, or a series that goes on past its list, it is
    // this one that is finished, and not the series.
    final title =
        torrentFileLabel ??
        (next == null && !goesOn
            ? item.title
            : episodeCardTitle(l10n, item: item, episode: episode));
    return EndedPrompt(
      above: title == item.title ? null : item.title,
      // A title that ends in "?" or a year keeps that at its own end.
      said: l10n.playerFinished(
        keptInOwnDirection(
          title,
          page: Bidi.isRtlLanguage(l10n.localeName)
              ? TextDirection.rtl
              : TextDirection.ltr,
        ),
      ),
      next: next == null ? null : nextEpisodeButtonLabel(l10n, next),
    );
  }

  /// The series, over what is said of its episode.
  final String? above;
  final String said;

  /// What the button for the next episode says, or null without one.
  final String? next;

  @override
  String spoken(AppLocalizations l10n) => said;

  @override
  List<PlayerStop> get answers => [
    if (next != null) PlayerStop.playNext,
    PlayerStop.close,
    PlayerStop.startAgain,
  ];

  @override
  String label(PlayerStop answer, AppLocalizations l10n) => switch (answer) {
    PlayerStop.playNext when next != null => next!,
    PlayerStop.startAgain => l10n.startOver,
    PlayerStop.close => l10n.close,
    _ => super.label(answer, l10n),
  };

  /// There is nothing else left to press.
  @override
  bool takesFocus(DeviceClass device) => true;

  @override
  List<Object?> get _fields => [above, said, next];
}

/// The next episode is about to start. The film plays on under it.
final class UpNextPrompt extends PlayerPrompt {
  const UpNextPrompt({
    required this.title,
    this.number,
    this.length,
    this.rating,
    this.about,
    this.still,
    this.passes,
    this.counts = true,
  });

  factory UpNextPrompt._of(
    PlayerViewState view,
    AppLocalizations l10n,
    Episode next, {
    required bool counts,
  }) {
    String? known(String? text) =>
        text == null || text.trim().isEmpty ? null : text.trim();
    final title = episodeCardTitle(l10n, item: view.item, episode: next);
    final number = next.season > 0 && next.episode > 0
        ? l10n.playerSeasonEpisode(next.season, next.episode)
        : next.episode > 0
        ? l10n.playerEpisodeNumber(next.episode)
        : null;
    return UpNextPrompt(
      title: title,
      // An episode without a name is called by its number already, and beside a
      // name a number that is only the place in the list says nothing.
      number: number == title || !next.hasNumber ? null : number,
      length: switch (next.runtime) {
        final minutes? when minutes > 0 => l10n.playerRuntimeMinutes(minutes),
        _ => null,
      },
      rating: switch (next.rating) {
        final rating? when rating > 0 => rating.toStringAsFixed(1),
        _ => null,
      },
      about: known(next.description),
      still: known(next.posterUrl),
      passes: view.upNextPasses == 0
          ? null
          : l10n.playerNextSkips(view.upNextPasses),
      counts: counts,
    );
  }

  /// How many seconds it waits before it goes on by itself.
  static const seconds = 15;

  /// The episode's own name, or its number.
  final String title;

  /// "S1 E4".
  final String? number;
  final String? length;
  final String? rating;
  final String? about;

  /// The address of its picture.
  final String? still;

  /// "Skips 2 filler episodes", or null where it is the very next.
  final String? passes;

  /// Whether it goes on by itself.
  final bool counts;

  /// What stands over the title, with so many seconds [left]: "Next episode in
  /// 9 s". Without them it only says what it is.
  String countText(AppLocalizations l10n, int? left) =>
      left == null ? l10n.playerNextEpisode : l10n.playerNextEpisodeIn(left);

  /// What stands under it: "S2 E5 · 48 min", or what it passes over instead of the
  /// length.
  String? get facts {
    final parts = [?number, ?(passes ?? length)];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  /// The time once, and not what is left: that would be read out as it changes.
  @override
  String spoken(AppLocalizations l10n) => [
    l10n.playerNameAndState(l10n.upNext, [?number, title].join(' · ')),
    ?passes,
    if (counts) l10n.playerNextStartsAfter(seconds),
  ].join('\n');

  @override
  List<PlayerStop> get answers => const [
    PlayerStop.playNext,
    PlayerStop.notNext,
  ];

  @override
  String label(PlayerStop answer, AppLocalizations l10n) => switch (answer) {
    PlayerStop.playNext => l10n.playNow,
    PlayerStop.notNext => l10n.cancel,
    _ => super.label(answer, l10n),
  };

  /// Everywhere else Space goes on pausing the film, N plays the next episode,
  /// Escape says no, and Tab goes to the card.
  @override
  bool takesFocus(DeviceClass device) => device == DeviceClass.tv;

  @override
  bool goesOnFrom(PlayerPrompt? before) =>
      before is UpNextPrompt &&
      before.number == number &&
      before.title == title;

  @override
  List<Object?> get _fields => [
    title,
    number,
    length,
    rating,
    about,
    still,
    passes,
    counts,
  ];
}

/// A single button beside the bars, without a card: a chip.
sealed class ChipPrompt extends PlayerPrompt {
  const ChipPrompt({required this.said});

  /// What a press does.
  final String said;

  IconData get glyph;

  @override
  String spoken(AppLocalizations l10n) => said;
}

/// The Wi-Fi wants a sign-in before anything else loads, and the film waits for
/// that.
final class SignInPrompt extends ChipPrompt {
  const SignInPrompt(String said) : super(said: said);

  @override
  IconData get glyph => Icons.wifi_outlined;

  @override
  List<Object?> get _fields => [said];
}

/// A part of the film that can be skipped plays just now.
final class SkipPrompt extends ChipPrompt {
  const SkipPrompt({
    required super.said,
    required this.to,
    this.advances = false,
  });

  static SkipPrompt? _of(
    PlayerViewState view,
    PlaybackValue value,
    AppLocalizations l10n, {
    required Episode? next,
  }) {
    // Where the seek can't land there is nothing to press. That it can is known
    // late with some torrents, and the chip comes then.
    if (view.isLive || !value.seekable) return null;
    final part = segmentAt(view.skipSegments, value.position);
    if (part == null) return null;
    final advances = part.type == SkipType.outro && next != null;
    final end = _time(part.endTime);
    // Of a film in the making only what is there can be gone to.
    if (value.stretch case (from: _, :final to)? when end > to) return null;
    return SkipPrompt(
      said: switch (part.type) {
        SkipType.outro when advances => l10n.playerNextEpisode,
        SkipType.intro => l10n.skipIntro,
        SkipType.recap => l10n.skipRecap,
        SkipType.outro || SkipType.unknown => l10n.skipOutro,
      },
      to: advances ? _pastTheEnd(end, value.duration) : end,
      advances: advances,
    );
  }

  static Duration _time(double seconds) =>
      Duration(milliseconds: (seconds * 1000).round());

  /// Where a seek has to land so that the episode is over, here and with the
  /// trackers: they go by the last place that was played, and credits often begin
  /// earlier. Whoever opens it again starts it over.
  static Duration _pastTheEnd(Duration end, Duration length) =>
      placeOnceSeen(end, duration: length);

  /// Where a press seeks to.
  final Duration to;

  /// Whether a press also offers the next episode.
  final bool advances;

  @override
  IconData get glyph =>
      advances ? Icons.skip_next_outlined : Icons.fast_forward_outlined;

  @override
  List<Object?> get _fields => [said, to, advances];
}

/// Another place that the film can go to, just after it has begun. It stands
/// beside the clock and is there with the controls (`BarPlaces.offer`), whatever
/// [PlayerPrompt] is up.
@immutable
sealed class PlaceHint {
  const PlaceHint(this.said);

  static PlaceHint? of(
    PlayerViewState view, {
    required AppLocalizations l10n,
    bool covered = false,
  }) {
    if (covered || view.appInPip || !view.pictureUp || view.ended != null) {
      return null;
    }
    if (view.otherPlace case final there?) {
      final time = clockText(there.position);
      return GoOnHint(
        l10n.playerGoOnFrom(time),
        does: l10n.playerGoOnFromOtherDevice(time),
      );
    }
    final from = view.resumeHint;
    return from == null
        ? null
        : StartOverHint(l10n.pausedAt(clockText(from.position)));
  }

  final String said;

  /// How long the controls stay that come up with it: time to read it, and to
  /// get to it.
  static const stays = Duration(seconds: 6);

  /// What stands on its button: what a press does. A screen reader says `named`
  /// instead where that is set, and `below` after it: why it is offered.
  PlaceHintFace face(AppLocalizations l10n);

  /// What a screen reader says as it comes: the whole of its [face].
  String spoken(AppLocalizations l10n) {
    final (glyph: _, :title, :named, :below) = face(l10n);
    return [named ?? title, ?below].join('\n');
  }

  @override
  bool operator ==(Object other) =>
      other is PlaceHint &&
      other.runtimeType == runtimeType &&
      other.said == said;

  @override
  int get hashCode => Object.hash(runtimeType, said);
}

/// The player has gone on from where it was left, "Paused at 31:04", and can
/// begin again instead.
final class StartOverHint extends PlaceHint {
  const StartOverHint(super.said);

  @override
  PlaceHintFace face(AppLocalizations l10n) => (
    glyph: Icons.replay_outlined,
    title: l10n.startOver,
    named: null,
    below: said,
  );
}

/// Another device has left the film somewhere else, and has said so only now:
/// "Go on from 41:12".
final class GoOnHint extends PlaceHint {
  const GoOnHint(super.said, {required this.does});

  /// The same for a screen reader, which also says what place that is.
  final String does;

  @override
  PlaceHintFace face(AppLocalizations l10n) =>
      (glyph: Icons.devices_outlined, title: said, named: does, below: null);
}

/// The words and the glyph of a [PlaceHint].
typedef PlaceHintFace = ({
  IconData glyph,
  String title,
  String? named,
  String? below,
});
