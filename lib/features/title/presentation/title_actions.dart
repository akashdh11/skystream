import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusGroup,
        FocusGroupKind,
        InitialFocus,
        NfButton,
        NfButtonProgress,
        NfButtonSize,
        NfButtonStyle,
        NfContext,
        NfIconButton,
        NfIconButtonStyle,
        NfIcons,
        NfOverArt,
        NfToast,
        NfToastKind,
        NfToasts,
        NfUpcoming;
import 'package:skystream/common/extensions/title_kind.dart' show TitleKind;
import 'package:skystream/features/title/application/title_page_key.dart';
import 'package:skystream/features/title/application/title_seasons.dart'
    show seasonNumberIn;
import 'package:skystream/features/title/domain/play_plan.dart';
import 'package:skystream/features/title/presentation/download_control.dart'
    show titleDownloadWidthOf;
import 'package:skystream/features/title/presentation/second_press.dart';
import 'package:skystream/features/title/presentation/title_auto_play.dart'
    show KeepsAutoPlay;
import 'package:skystream/features/title/presentation/title_last_buttons.dart';
import 'package:skystream/features/title/presentation/title_layouts.dart'
    show TitleSizes;
import 'package:skystream/features/title/presentation/title_menu.dart';
import 'package:skystream/features/title/presentation/title_progress.dart';
import 'package:skystream/features/title/presentation/title_states.dart'
    show TitleOffer;
import 'package:skystream/features/title/presentation/title_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The stop of Play.
const String titlePlayStop = 'title-play';

/// The stop of Bookmark, under the title's facts.
const String bookmarkStop = 'title-bookmark';

/// What can be done with the title of a provider or an add-on, under its facts
/// (plan 4B, Task 4B-4): Play and Bookmark, and on a wider page Download, and
/// Trailer where the line has room for it ([TitleButtonsLine]). A TMDB or an AniList
/// title has more (`TitleFindActions`).
///
/// Both are there from the first frame, and stay where they are. On a phone
/// Play fills the row beside Bookmark's disc, and where large text leaves its
/// longest usual label no room there, Bookmark lies under it with its word. On a
/// wider page Play has room for that label from the start. A title with nothing to play has no Play: in its place stands that it
/// is still to come, or its [note], which says why, when there is one, and else
/// Bookmark with its word. Where something can be done about that, [noteOffer], its
/// button stands in Play's place from the first frame, and the note comes under
/// both. With nothing to do there is nothing.
///
/// Its stops are `title-play`, `title-bookmark` and [noteOffer]'s.
class TitleActions extends ConsumerStatefulWidget {
  const TitleActions({
    super.key,
    required this.page,
    required this.sizes,
    required this.isComingSoon,
    required this.note,
    required this.noteOffer,
    required this.onOffer,
    required this.onPlay,
    this.canPlay = true,
    this.spare = 0,
    this.isSpareKept = true,
  });

  final TitlePageKey page;
  final TitleSizes sizes;

  /// Whether the title is there, or may still come: without one there is no
  /// Play.
  final bool canPlay;

  /// How much of the room at the end only a line of all the buttons may take: the
  /// words above it end there.
  final double spare;

  /// Whether [spare] stays, whatever the title turns out to be ([TitleButtonsLine]).
  final bool isSpareKept;

  /// Whether the title isn't out yet: then it has no Play.
  final bool isComingSoon;

  /// Why the title has nothing to play, or null.
  final String? note;

  /// What can be done about [note], or null.
  final TitleOffer? noteOffer;
  final ValueChanged<TitleOffer> onOffer;

  final VoidCallback onPlay;

  @override
  ConsumerState<TitleActions> createState() => _TitleActionsState();
}

class _TitleActionsState extends ConsumerState<TitleActions> {
  final LastButtons _last = LastButtons();

  @override
  Widget build(BuildContext context) {
    final TitleActions(
      :page,
      :sizes,
      :isComingSoon,
      :note,
      :noteOffer,
      :onOffer,
      :onPlay,
      :canPlay,
      :spare,
      :isSpareKept,
    ) = widget;
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final style = tokens.typography.body.copyWith(color: NfOverArt.quiet);
    final hasPlay =
        ref.watch(page.plan.select((plan) => plan is! PlayNothing)) && canPlay;
    Widget inWords(Widget child) => Padding(
      padding: EdgeInsetsDirectional.only(end: spare),
      child: child,
    );
    final why = note == null
        ? null
        : Text(
            note,
            key: const ValueKey<String>('title-no-sources'),
            style: style,
          );
    // It stands from the first frame, also where [note] comes with the title:
    // Bookmark would move from under a finger else.
    final offer = hasPlay || isComingSoon ? null : noteOffer;
    final help = offer?.labelOf(AppLocalizations.of(context)!);
    final hasMain = hasPlay || isComingSoon;
    final keepsRoom = hasMain && playKeepsRoom(ref, page);
    // [place] is where Play stands in a wide page's line.
    Widget mainOf([TitlePlayPlace? place]) => hasPlay
        ? InitialFocus(
            stopId: titlePlayStop,
            child: TitlePlayButton(
              page: page,
              sizes: sizes,
              place: place,
              onPressed: onPlay,
            ),
          )
        : TitleComingSoon(sizes: sizes, width: place?.width);
    final other = hasMain
        ? null
        : offer == null
        ? why
        : InitialFocus(
            stopId: offer.stop,
            child: NfButton(
              label: help!,
              icon: NfIcons.puzzle,
              style: NfButtonStyle.filled,
              size: NfButtonSize.l,
              onPressed: () => onOffer(offer),
              stopId: offer.stop,
              order: 0,
            ),
          );
    Widget explained(Widget buttons) => offer == null
        ? buttons
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            spacing: spacing.s8,
            children: [buttons, if (why != null) inWords(why)],
          );
    Widget group(FocusGroupKind kind, Widget buttons) => FocusGroup(
      id: 'title-actions',
      kind: kind,
      // On into the episodes beside the story.
      leavesAtEnd: true,
      // Before what is under it: a child of the page without an order comes
      // after those that have one.
      order: -4,
      child: buttons,
    );
    final word = TitleBookmarkButton(page: page, hasWord: true);
    final hasNothing = !hasMain && other == null;
    if (hasNothing) {
      final hasMark = ref.watch(page.bookmark.select((mark) => mark != null));
      if (!hasMark) return const SizedBox.shrink();
    }
    final helpWidth = help == null
        ? null
        : NfButton.widthOf(
            context,
            help,
            style: NfButtonStyle.filled,
            size: NfButtonSize.l,
            icon: true,
          );
    if (sizes.isWide || hasNothing) {
      // What stands first, or null where that is a sentence.
      final first = !sizes.isWide
          ? null
          : hasMain
          ? titlePlayWidthOf(context)
          : helpWidth;
      final hasDownload =
          sizes.isWide && ref.watch(page.ownSave.select((it) => it != null));
      return explained(
        group(
          FocusGroupKind.row,
          LayoutBuilder(
            builder: (context, room) {
              final line = first == null
                  ? null
                  : TitleButtonsLine.of(
                      context,
                      room: room.maxWidth,
                      spare: spare,
                      isSpareKept: isSpareKept,
                      first: first,
                      whole: keepsRoom
                          ? titlePlayWidthOf(
                              context,
                              progress: usualProgressOf(context),
                            )
                          : null,
                      hasDownload: hasDownload,
                      hasTrailers: false,
                    );
              final hasWords = line?.hasWords ?? true;
              return Padding(
                padding: EdgeInsetsDirectional.only(
                  end: line?.isOne ?? false ? 0 : spare,
                ),
                child: Wrap(
                  spacing: spacing.s12,
                  runSpacing: spacing.s12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (hasMain) mainOf(line?.play) else ?other,
                    if (hasWords)
                      word
                    else
                      TitleBookmarkButton(page: page, hasWord: false),
                    TitleMenuButton(page: page),
                    if (sizes.isWide)
                      ..._last.of(
                        ref,
                        page,
                        sizes: sizes,
                        hasWords: hasWords,
                        hasRoom: hasMain && (line?.hasTrailer ?? false),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      );
    }
    final main = hasMain ? mainOf() : other!;
    final disc =
        spacing.s8 +
        tokens.sizes.touchTarget +
        spacing.s8 +
        titleMenuWidthOf(context);
    final mainWidth = helpWidth ?? titlePlayWidthOf(context);
    return explained(
      LayoutBuilder(
        builder: (context, room) => mainWidth + disc <= room.maxWidth
            ? group(
                FocusGroupKind.row,
                Row(
                  children: [
                    Expanded(child: main),
                    SizedBox(width: spacing.s8),
                    TitleBookmarkButton(page: page, hasWord: false),
                    SizedBox(width: spacing.s8),
                    TitleMenuButton(page: page),
                  ],
                ),
              )
            : group(
                FocusGroupKind.list,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: spacing.s8,
                  children: [
                    main,
                    TitleBookmarkLine(page: page, mark: word),
                  ],
                ),
              ),
      ),
    );
  }
}

/// Whether Trailer stands on one line with what a provider's title has before it, in
/// [room], with [gap] between two: Play, or what stands in its place and is [first]
/// wide, Bookmark, the menu, Download, and where it [hasForget], "Remove from
/// history". It has no line of its own: TMDB may bring it
/// late, and what is under the buttons would move then.
bool titleTrailerFits(
  BuildContext context,
  double room, {
  required double gap,
  double? first,
  bool hasForget = false,
}) {
  final widths = [
    first ?? titlePlayWidthOf(context),
    titleBookmarkWidthOf(context),
    titleMenuWidthOf(context),
    titleDownloadWidthOf(context),
    if (hasForget)
      NfButton.widthOf(
        context,
        AppLocalizations.of(context)!.removeFromHistory,
        size: NfButtonSize.l,
        icon: true,
      ),
    titleTrailerWidthOf(context),
  ];
  return widths.reduce((a, b) => a + gap + b) <= room;
}

/// How the buttons of a page in a wide window stand: in one line for as long as that is
/// possible, up to the end of what is free beside the words, and else in as few lines
/// as they can, as wide as the words.
///
/// First Bookmark and Download become discs ([hasWords]), and then Play says less of how
/// far the person is ([play]). In several lines they are discs only where that saves one. Trailer has a place only in the one line ([hasTrailer]):
/// it may come late or never, and an empty line would stand there for it. The page has
/// its trailers further down too.
///
/// It is settled by what is known before the title is there, so that no button moves as
/// that comes.
@immutable
class TitleButtonsLine {
  const TitleButtonsLine._({
    required this.play,
    required this.isOne,
    required this.hasWords,
    required this.hasTrailer,
  });

  /// The line in [room], the last [spare] of which is past the words.
  ///
  /// What stands first is [first] wide, and [whole] with all that it says of how far the
  /// person is, or null where it says nothing of that. After it come [find], Bookmark
  /// and the menu, and later Download, where the page [hasDownload], and Trailer. Where
  /// the title [hasTrailers] for all that is known, they count like the others, and
  /// else Bookmark and Download keep their words before Trailer has its place.
  ///
  /// Where a list of episodes may still take [spare] away, for not every card says that
  /// its title is a series ([isSpareKept] is false), the first ones up to the menu stay
  /// within the words: they would move from under a finger else.
  factory TitleButtonsLine.of(
    BuildContext context, {
    required double room,
    required double spare,
    required bool isSpareKept,
    required double first,
    double? whole,
    double? find,
    required bool hasDownload,
    required bool hasTrailers,
  }) {
    final gap = context.nf.spacing.s12;
    final disc = titleMenuWidthOf(context);
    double after(List<double> widths) =>
        widths.fold(0, (sum, width) => sum + gap + width);
    double leftOf({required bool hasWords, required bool hasTrailer}) {
      final early = after([
        ?find,
        hasWords ? titleBookmarkWidthOf(context) : disc,
        disc,
      ]);
      final late = after([
        if (hasDownload) hasWords ? titleDownloadWidthOf(context) : disc,
        if (hasTrailer) titleTrailerWidthOf(context),
      ]);
      final left = room - early - late;
      return isSpareKept ? left : math.min(left, room - spare - early);
    }

    TitlePlayPlace playIn(double left) => whole == null
        ? TitlePlayPlace(width: first)
        : TitlePlayPlace(width: math.min(whole, left), most: left);
    for (final (hasWords, hasTrailer) in [
      (true, true),
      if (!hasTrailers) (true, false),
      (false, true),
      (false, false),
    ]) {
      final left = leftOf(hasWords: hasWords, hasTrailer: hasTrailer);
      if (left >= (whole ?? first)) {
        return TitleButtonsLine._(
          play: playIn(left),
          isOne: true,
          hasWords: hasWords,
          hasTrailer: hasTrailer,
        );
      }
    }
    final left = leftOf(hasWords: false, hasTrailer: false);
    if (left >= first) {
      return TitleButtonsLine._(
        play: playIn(left),
        isOne: true,
        hasWords: false,
        hasTrailer: false,
      );
    }
    // Several lines. Play shares its own with [find], if there is room for both.
    final words = room - spare;
    final beside = words - after([?find]);
    final play = playIn(beside >= first ? beside : math.max(first, words));
    int linesOf({required bool hasWords}) {
      var lines = 1;
      var end = play.width;
      for (final width in [
        ?find,
        hasWords ? titleBookmarkWidthOf(context) : disc,
        disc,
        if (hasDownload) hasWords ? titleDownloadWidthOf(context) : disc,
      ]) {
        end += gap + width;
        if (end <= words) continue;
        lines++;
        end = width;
      }
      return lines;
    }

    return TitleButtonsLine._(
      play: play,
      isOne: false,
      hasWords: linesOf(hasWords: true) <= linesOf(hasWords: false),
      hasTrailer: false,
    );
  }

  final TitlePlayPlace play;

  /// Whether they stand in one line, which may go on past the words.
  final bool isOne;

  /// Whether Bookmark and Download have their words.
  final bool hasWords;

  final bool hasTrailer;
}

/// Where Play stands in its line on a wide page or a TV: how wide it is.
///
/// With how far the person is in it, Play takes more room than its name. It is as wide
/// before its name is known as after, so that nothing beside it moves, and says less
/// where the others need the room ([progressIn]).
@immutable
class TitlePlayPlace {
  const TitlePlayPlace({required this.width, this.most = double.infinity});

  /// The place on a TV, in [room], which Play shares with Bookmark and the menu, [gap]
  /// apart; [keepsRoom] says whether it has any for how far the person is
  /// ([playKeepsRoom]).
  factory TitlePlayPlace.onTv(
    BuildContext context, {
    required bool keepsRoom,
    required double room,
    required double gap,
  }) {
    final least = titlePlayWidthOf(context);
    if (!keepsRoom) return TitlePlayPlace(width: least);
    final beside =
        room -
        gap -
        titleMenuWidthOf(context) -
        gap -
        titleBookmarkWidthOf(context);
    // Where not even its name has room there, it has a line of its own.
    final most = beside >= least ? beside : math.max(least, room);
    return TitlePlayPlace(
      width: math.min(
        titlePlayWidthOf(context, progress: usualProgressOf(context)),
        most,
      ),
      most: most,
    );
  }

  /// How wide Play is at the least, from the first frame on.
  final double width;

  /// How wide it may be, for what it says of how far the person is.
  final double most;
}

/// That the title is still to come, in Play's place and at its size, so that
/// Bookmark stays where it is. It is for reading.
class TitleComingSoon extends StatelessWidget {
  const TitleComingSoon({super.key, required this.sizes, this.width});

  final TitleSizes sizes;

  /// How wide Play was, or null for what it is without anything to go on with.
  final double? width;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(
      minHeight: context.nf.sizes.buttonL,
      maxWidth: sizes.isWide
          ? width ?? titlePlayWidthOf(context)
          : double.infinity,
    ),
    child: NfUpcoming(
      label: AppLocalizations.of(context)!.comingSoon,
      oneLine: true,
    ),
  );
}

/// How wide Play is with the longest of its usual labels, and [progress] after it.
double titlePlayWidthOf(BuildContext context, {NfButtonProgress? progress}) {
  final l10n = AppLocalizations.of(context)!;
  double widthOf(String label) =>
      playWidthOf(context, label, progress: progress);
  return [
    l10n.playEpisode(l10n.resume, 10, 10),
    l10n.titlePlaySpecial(l10n.resume, 10),
    l10n.titleOpening,
  ].map(widthOf).reduce(math.max);
}

/// How wide Bookmark is with the longer of its two words.
double titleBookmarkWidthOf(BuildContext context) {
  final l10n = AppLocalizations.of(context)!;
  return [
    for (final word in [l10n.bookmark, l10n.titleBookmarked])
      NfButton.widthOf(context, word, size: NfButtonSize.l, icon: true),
  ].reduce(math.max);
}

/// What Play says on a page, of a title that is known: "Play", "Resume S2 E4".
String _playLabelOf(WidgetRef ref, TitlePageKey page, AppLocalizations l10n) {
  final plan = ref.watch(page.plan);
  final seasons = ref.watch(page.shelf.select((shelf) => shelf?.seasons));
  final isFilm = ref.watch(
    page.shelf.select((shelf) => shelf?.kind == TitleKind.film),
  );
  final resume = playResumesAt(ref, page);
  return switch (plan) {
    // Which of its copies plays is no episode of a film, whatever number that
    // copy was sent with.
    PlayThis() when isFilm => resume == null ? l10n.play : l10n.resume,
    // Its words come with the rest of the title, in one frame.
    PlayThis(:final episode) when seasons != null => playTextOf(
      PlayThis(episode, resume: resume),
      l10n,
      season: seasons.length > 1 && episode != null
          ? seasonNumberIn(seasons, episode)
          : null,
    ),
    _ => l10n.play,
  };
}

/// Play, which says what it plays, and "Opening…" while a press waits for that
/// (`TitlePress`; 4B-R7). Where it goes on in the middle of something it says how far
/// the person is there: by a ring round its sign, and by "36 min left" after its name, as
/// much of that as it has room for ([progressIn]). The ring stays while the press waits.
/// It alone is built again as that changes.
///
/// A screen reader hears all of it in one: "Resume S1 E3, 40% watched, 36 minutes
/// left".
class TitlePlayButton extends ConsumerWidget {
  const TitlePlayButton({
    super.key,
    required this.page,
    required this.sizes,
    this.place,
    required this.onPressed,
  });

  final TitlePageKey page;
  final TitleSizes sizes;

  /// Its place in a wide page's line, or null where it fills one.
  final TitlePlayPlace? place;

  /// Null while it is out of use.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final label = _playLabelOf(ref, page, l10n);
    final isWaiting = ref.watch(page.opensPlay);
    final at = playResumesAt(ref, page);
    Widget buttonIn(double room) => NfButton(
      label: isWaiting ? l10n.titleOpening : label,
      progress: at == null
          ? null
          : isWaiting
          ? NfButtonProgress(value: at.fraction)
          : progressIn(context, at, label: label, room: room),
      semanticLabel: at == null
          ? null
          : isWaiting
          ? l10n.titleOpening
          : [label, spokenProgressOf(at, l10n)].join(', '),
      icon: NfIcons.play,
      // Every button of a TV rests the same: the kit draws the focus.
      style: sizes == TitleSizes.tv
          ? NfButtonStyle.tonal
          : NfButtonStyle.filled,
      size: NfButtonSize.l,
      onPressed: onPressed,
      stopId: titlePlayStop,
      order: 0,
    );
    return KeepsAutoPlay(
      child: sizes.isWide
          // As wide as that from the start, so Bookmark stays where it is when
          // the label comes.
          ? ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: place?.width ?? titlePlayWidthOf(context),
              ),
              child: buttonIn(place?.most ?? double.infinity),
            )
          : LayoutBuilder(
              builder: (context, room) => SizedBox(
                width: double.infinity,
                child: buttonIn(room.maxWidth),
              ),
            ),
    );
  }
}

/// Bookmark under the title's facts: a disc, or a button that [hasWord]. It is
/// there once there is something to bookmark, and the disc's place from the
/// first frame.
class TitleBookmarkButton extends ConsumerWidget {
  const TitleBookmarkButton({
    super.key,
    required this.page,
    required this.hasWord,
    this.after,
  });

  final TitlePageKey page;
  final bool hasWord;

  /// What the focus can come here from in the middle of two presses, or null.
  final SecondPress? after;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final mark = ref.watch(page.bookmark);
    if (mark == null) {
      return SizedBox(width: hasWord ? 0 : titleMenuWidthOf(context));
    }
    void mean() => _pressBookmark(context, ref, page);
    final press = after?.guard(mean) ?? mean;
    return hasWord
        ? NfButton(
            label: mark ? l10n.titleBookmarked : l10n.bookmark,
            icon: mark ? NfIcons.bookmarked : NfIcons.bookmark,
            style: NfButtonStyle.tonal,
            size: NfButtonSize.l,
            // A switch, as Home's: TalkBack says "on" and "off" at once. It is
            // called what it shows, so that a voice command finds it.
            toggled: mark,
            onPressed: press,
            stopId: bookmarkStop,
            order: 2,
          )
        : NfIconButton(
            icon: NfIcons.bookmark,
            selectedIcon: NfIcons.bookmarked,
            selected: mark,
            tooltip: mark ? l10n.removeFromBookmarks : l10n.addToBookmarks,
            name: l10n.bookmark,
            style: NfIconButtonStyle.tonal,
            size: NfButtonSize.l,
            onPressed: press,
            stopId: bookmarkStop,
            order: 2,
          );
  }
}

/// Bookmark with its word on a line of its own, and the menu beside it, where a phone's
/// large text leaves no room for them beside Play.
class TitleBookmarkLine extends StatelessWidget {
  const TitleBookmarkLine({super.key, required this.page, required this.mark});

  final TitlePageKey page;
  final Widget mark;

  @override
  Widget build(BuildContext context) {
    return FocusGroup(
      id: 'title-actions-last',
      kind: FocusGroupKind.row,
      order: 2,
      child: Row(
        children: [
          Expanded(child: mark),
          SizedBox(width: context.nf.spacing.s8),
          TitleMenuButton(page: page),
        ],
      ),
    );
  }
}

/// Bookmark in the page's header, once the one under the facts has scrolled away
/// (4B-R5). While there is nothing to bookmark yet it is the same button, switched
/// off.
///
/// Its stop is [stopId].
class TitleHeaderBookmark extends ConsumerWidget {
  const TitleHeaderBookmark({
    super.key,
    required this.page,
    required this.stopId,
  });

  final TitlePageKey page;
  final String stopId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final mark = ref.watch(page.bookmark);
    return NfIconButton(
      icon: NfIcons.bookmark,
      selectedIcon: NfIcons.bookmarked,
      selected: mark ?? false,
      tooltip: mark ?? false ? l10n.removeFromBookmarks : l10n.addToBookmarks,
      name: l10n.bookmark,
      style: NfIconButtonStyle.floating,
      size: NfButtonSize.m,
      onPressed: mark == null ? null : () => _pressBookmark(context, ref, page),
      stopId: stopId,
    );
  }
}

/// Bookmark was pressed. What can't be written is said, as on the cards and in
/// Library, while the page is there.
void _pressBookmark(BuildContext context, WidgetRef ref, TitlePageKey page) =>
    ref
        .read(page.bookmark.notifier)
        .press(
          onFailed: ({required wasAdding}) {
            if (!context.mounted) return;
            final l10n = AppLocalizations.of(context)!;
            NfToasts.of(context).show(
              NfToast(
                wasAdding ? l10n.bookmarkAddFailed : l10n.libraryRemoveFailed,
                kind: NfToastKind.error,
              ),
            );
          },
        );
