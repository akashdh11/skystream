import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show NfButton, NfButtonProgress, NfButtonSize, NfButtonStyle;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/features/title/application/other_player.dart'
    show otherPlayerProvider;
import 'package:skystream/features/title/application/title_page_key.dart';
import 'package:skystream/features/title/domain/play_plan.dart';
import 'package:skystream/features/title/presentation/title_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Whether what plays the title starts it where the person left it. Another player
/// may take no place, and starts at 0:00.
bool _takesPlace(WidgetRef ref) =>
    ref.watch(otherPlayerProvider.select((other) => other?.takesPlace ?? true));

/// Where Play goes on in what it plays, while it says "Resume", or null.
ResumeAt? playResumesAt(WidgetRef ref, TitlePageKey page) {
  final takesPlace = _takesPlace(ref);
  final resume = ref.watch(
    page.plan.select((plan) => plan is PlayThis ? plan.resume : null),
  );
  return takesPlace ? resume : null;
}

/// Whether Play keeps room for how far the person is, so that Bookmark stays where it is
/// as the title lands: where the history said as the page opened that they are in the
/// middle of something, for as long as the page is open, and from when Play goes on
/// somewhere. Never where another player takes no place.
bool playKeepsRoom(WidgetRef ref, TitlePageKey page) {
  final takesPlace = _takesPlace(ref);
  final wasMidway = ref.watch(
    page.begun.select((begun) => begun?.isMidway ?? false),
  );
  final goesOn = ref.watch(
    page.plan.select((plan) => plan is PlayThis && plan.resume != null),
  );
  return takesPlace && (wasMidway || goesOn);
}

/// What a button keeps room for: the ring and the words of two digits, whatever they turn
/// out to be, so that nothing moves as the minutes pass.
NfButtonProgress usualProgressOf(BuildContext context) => NfButtonProgress(
  value: 0,
  left: inOwnDirection(
    context,
    AppLocalizations.of(context)!.homeMinutesLeft(88),
  ),
);

/// How a button with [label] in [room] says where it goes on at [at] (the owner, 29
/// December 2026): always by the ring round its sign, and after its name as much of
/// "36 min left" as there is room for, "36 min" or nothing. The button's own name is
/// never cut for it.
NfButtonProgress progressIn(
  BuildContext context,
  ResumeAt at, {
  required String label,
  required double room,
}) {
  final l10n = AppLocalizations.of(context)!;
  for (final words in [leftTextOf(at, l10n), shortLeftTextOf(at, l10n)]) {
    final progress = NfButtonProgress(
      value: at.fraction,
      left: inOwnDirection(context, words),
    );
    if (playWidthOf(context, label, progress: progress) <= room) {
      return progress;
    }
  }
  return NfButtonProgress(value: at.fraction);
}

/// How wide Play lies with [label] and [progress], given the room.
double playWidthOf(
  BuildContext context,
  String label, {
  NfButtonProgress? progress,
}) => NfButton.widthOf(
  context,
  label,
  style: NfButtonStyle.filled,
  size: NfButtonSize.l,
  icon: true,
  progress: progress,
);
