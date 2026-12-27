/// The download control of a title's page (plan 4E, Task 4E-6; 4E-R6): on an
/// episode's card, and among the title's own buttons for a film.
library;

import 'package:flutter/services.dart'
    show KeyEvent, KeyUpEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEngine,
        FocusGroup,
        FocusGroupKind,
        NfButton,
        NfButtonSize,
        NfButtonStyle,
        NfContext,
        NfDownloadRing,
        NfIconButton,
        NfIconButtonStyle,
        NfRing,
        OptionsRegion,
        afterFrameFocus;
import 'package:sky_core/sky_core.dart' show Episode;
import 'package:skystream/common/downloads/download_look.dart';
import 'package:skystream/common/downloads/download_shown.dart';
import 'package:skystream/common/widgets/focus_follow.dart'
    show stopBelow, stopIdOf;
import 'package:skystream/features/title/application/title_download.dart';
import 'package:skystream/features/title/application/title_page_key.dart';
import 'package:skystream/features/title/application/title_seasons.dart'
    show seasonNumberOf;
import 'package:skystream/features/title/presentation/download_press.dart';
import 'package:skystream/features/title/presentation/episode_looks.dart';
import 'package:skystream/features/title/presentation/second_press.dart';
import 'package:skystream/features/title/presentation/title_layouts.dart';
import 'package:skystream/features/title/presentation/title_menu.dart'
    show titleMenuWidthOf;
import 'package:skystream/features/title/presentation/title_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The stop of the title's own Download.
const String titleDownloadStop = 'title-download';

/// Presses the download of [episode] on [page], or of the film for null.
void pressDownload(
  BuildContext context,
  WidgetRef ref,
  TitlePageKey page,
  Episode? episode,
) => ref.read(downloadPressedProvider)(context, (
  page: page,
  episode: episode,
  state: ref.read(page.saves)?.stateOf(episode),
));

/// The download control of the episode that looks like [look], for the end of
/// its card (`EpisodeCard.end`). It alone hears that download, and is built again
/// when it shows something else.
///
/// It shows nothing where none is to stand ([TitleSavesState.shownOf]), and while
/// episodes are selected: a press on the card ticks then.
///
/// ## On a TV
///
/// It is a mark on the card and no stop: OK held opens the menu, which has
/// "Download". So an episode without a download has no mark: an arrow that no key
/// reaches would only ask for one.
///
/// ## With a keyboard
///
/// Tab goes from the card to it and on to the next card. The arrows go from card
/// to card, and from it as from its card; the one towards the card goes there. It
/// is no stop of the focus engine, which would have the arrows land on it. Its
/// menu is the card's.
///
/// A screen reader hears a button of its own, after the card, on a TV the state
/// in the card's own words. It is no live region: forty that run would never let
/// anybody listen.
class EpisodeDownload extends ConsumerStatefulWidget {
  const EpisodeDownload({
    super.key,
    required this.page,
    required this.look,
    required this.stop,
    required this.onOptions,
  });

  final TitlePageKey page;
  final EpisodeLook look;

  /// The stop of its card.
  final String stop;

  /// Opens the card's menu.
  final void Function(Offset? at) onOptions;

  @override
  ConsumerState<EpisodeDownload> createState() => _EpisodeDownloadState();
}

class _EpisodeDownloadState extends ConsumerState<EpisodeDownload> {
  final _node = FocusNode(debugLabel: 'an episode\'s download');

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  static final _arrows = {
    LogicalKeyboardKey.arrowUp: TraversalDirection.up,
    LogicalKeyboardKey.arrowDown: TraversalDirection.down,
    LogicalKeyboardKey.arrowLeft: TraversalDirection.left,
    LogicalKeyboardKey.arrowRight: TraversalDirection.right,
  };

  /// The arrows, as from the card.
  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    final direction = _arrows[event.logicalKey];
    if (event is KeyUpEvent || direction == null) return KeyEventResult.ignored;
    final card = stopBelow(FocusScope.of(context), widget.stop);
    if (card == null) return KeyEventResult.ignored;
    final back = switch (Directionality.of(context)) {
      TextDirection.ltr => TraversalDirection.left,
      TextDirection.rtl => TraversalDirection.right,
    };
    direction == back ? card.requestFocus() : card.focusInDirection(direction);
    return KeyEventResult.handled;
  }

  /// Nothing to show. A focus that was here goes to the card.
  Widget _nothing() {
    if (_node.hasFocus) {
      final engine = FocusEngine.of(context);
      final routeKey = widget.page.routeKey;
      final stop = widget.stop;
      afterFrameFocus(() => engine.focusStop(routeKey, stop));
    }
    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    final EpisodeDownload(:page, :look) = widget;
    if (look.isTicked != null) return _nothing();
    final EpisodeLook(:episode, :isOut) = look;
    final shown = ref.watch(
      page.saves.select((saves) => saves?.shownOf(episode, isOut: isOut)),
    );
    final isTv = context.nf.device == DeviceClass.tv;
    if (shown == null || isTv && shown.look == DownloadLook.none) {
      return _nothing();
    }
    final l10n = AppLocalizations.of(context)!;
    if (isTv) {
      return Semantics(
        label: shown.spokenOn(l10n),
        child: IgnorePointer(
          child: NfDownloadRing(
            icon: shown.icon,
            ring: shown.ringOn(l10n) ?? const NfRing(),
          ),
        ),
      );
    }
    final title = ref.read(page.saves)!.title;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onKeyEvent: _onKey,
      child: OptionsRegion(
        onOptions: widget.onOptions,
        child: NfIconButton(
          icon: shown.icon,
          ring: shown.ringOn(l10n),
          tooltip: shown.nameOn(l10n),
          name: shown.spokenOn(
            l10n,
            name: episode.hasNumber
                ? episodeNumberOf(episode, l10n, seasonNumberOf(title, episode))
                : look.title,
          ),
          focusNode: _node,
          onPressed: () => pressDownload(context, ref, page, episode),
        ),
      ),
    );
  }
}

/// The title's own Download, or null while the page shows none
/// ([titleOwnSaveProvider]). It comes after Bookmark, and on the page of a TMDB or
/// an AniList title where [LastButtons] says, [order]th among the buttons. Without its
/// word it is a disc ([TitleDownloadButton.hasWord]).
Widget? downloadButtonOf(
  WidgetRef ref,
  TitlePageKey page, {
  required TitleSizes sizes,
  int order = 3,
  bool hasWord = true,
}) => ref.watch(page.ownSave.select((it) => it != null))
    ? TitleDownloadButton(
        page: page,
        sizes: sizes,
        order: order,
        hasWord: hasWord,
      )
    : null;

/// How wide Download is with the longest of its words.
double titleDownloadWidthOf(BuildContext context) {
  final l10n = AppLocalizations.of(context)!;
  return [
    for (final look in DownloadLook.values)
      NfButton.widthOf(
        context,
        DownloadShown(look).wordOn(l10n),
        style: NfButtonStyle.tonal,
        size: NfButtonSize.l,
        icon: true,
      ),
  ].reduce((a, b) => a > b ? a : b);
}

/// [downloadButtonOf] on a line of its own right under the others, where they fill
/// theirs: on a phone. Nothing on a wider page, whose buttons have it among them.
class TitleDownloadLine extends ConsumerWidget {
  const TitleDownloadLine({super.key, required this.page, required this.sizes});

  final TitlePageKey page;
  final TitleSizes sizes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final button = sizes.isWide
        ? null
        : downloadButtonOf(ref, page, sizes: sizes);
    if (button == null) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsetsDirectional.only(top: context.nf.spacing.s8),
      child: FocusGroup(
        id: titleDownloadStop,
        kind: FocusGroupKind.row,
        leavesAtEnd: true,
        // With the buttons over it, and after them.
        order: -3,
        child: button,
      ),
    );
  }
}

/// Download among a title's buttons: "Download", then how it goes, "37%", and
/// "Downloaded". It is as wide as its longest word from the start, so that what
/// stands after it stays where it is, and holds its place until it is known what
/// it says. Where the line has no room for that ([hasWord] is false) it is a disc, which
/// shows the same by its sign and the ring round it, as an episode's does.
///
/// Its stop is [titleDownloadStop]. When it goes while it has the focus, a second
/// press of OK does nothing where that goes ([SecondPress]).
class TitleDownloadButton extends ConsumerStatefulWidget {
  const TitleDownloadButton({
    super.key,
    required this.page,
    required this.sizes,
    required this.order,
    this.hasWord = true,
  });

  final TitlePageKey page;
  final TitleSizes sizes;

  /// Its place among the title's buttons, for the focus.
  final int order;

  final bool hasWord;

  @override
  ConsumerState<TitleDownloadButton> createState() =>
      _TitleDownloadButtonState();
}

class _TitleDownloadButtonState extends ConsumerState<TitleDownloadButton> {
  SecondPress? _second;

  @override
  void deactivate() {
    if (stopIdOf(FocusManager.instance.primaryFocus) == titleDownloadStop) {
      _second?.begin();
    }
    super.deactivate();
  }

  @override
  Widget build(BuildContext context) {
    final TitleDownloadButton(:page, :sizes, :order, :hasWord) = widget;
    final l10n = AppLocalizations.of(context)!;
    _second = ref.watch(titleSecondPressProvider(page));
    final own = ref.watch(page.ownSave);
    final shown = own?.shown;
    void press() => pressDownload(context, ref, page, own?.entry);
    if (!hasWord) {
      return shown == null
          ? SizedBox.square(dimension: titleMenuWidthOf(context))
          : NfIconButton(
              icon: shown.icon,
              ring: shown.ringOn(l10n),
              tooltip: shown.nameOn(l10n),
              name: shown.spokenOn(l10n),
              style: NfIconButtonStyle.tonal,
              size: NfButtonSize.l,
              onPressed: press,
              stopId: titleDownloadStop,
              order: order,
            );
    }
    return ConstrainedBox(
      constraints: BoxConstraints(
        minWidth: sizes.isWide
            ? titleDownloadWidthOf(context)
            : double.infinity,
        minHeight: context.nf.sizes.buttonL,
      ),
      child: shown == null
          ? const SizedBox.shrink()
          : NfButton(
              label: shown.wordOn(l10n),
              icon: shown.icon,
              ring: shown.ringOn(l10n),
              style: NfButtonStyle.tonal,
              size: NfButtonSize.l,
              semanticLabel: shown.spokenOn(l10n),
              onPressed: press,
              stopId: titleDownloadStop,
              order: order,
            ),
    );
  }
}
