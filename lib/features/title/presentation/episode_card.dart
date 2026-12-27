import 'dart:math' as math;

import 'package:collection/collection.dart' show IterableDoubleExtension;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        ArtworkKind,
        DeviceClass,
        NfArtwork,
        NfBadge,
        NfBadgeTone,
        NfCardMore,
        NfCheck,
        NfCheckValue,
        NfContext,
        NfFocusRing,
        NfIcons,
        NfInteractionKind,
        NfInteractionState,
        NfInteractive,
        NfLettersFeet,
        NfOwnWay,
        NfProgressBar,
        NfRingPlacement,
        NfSkeleton,
        NfTintedGround,
        NfTokens,
        RevealPolicy,
        ScrollReveal,
        reduceMotionOf,
        tvPx;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/widgets/focus_follow.dart' show stopIdOf;
import 'package:skystream/common/widgets/scaled_line_height.dart';
import 'package:skystream/common/widgets/text_size.dart';
import 'package:skystream/features/title/domain/episode_standing.dart';
import 'package:skystream/features/title/presentation/episode_looks.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// How far a card's content lies in from its edge, off a TV.
const double kEpisodeCardInset = 8;

/// The gap between two lines of the text.
const double _between = 3;

/// A card's measures: its corners, how far its content lies in from its edge, the
/// gap between the picture and the text, the disc on a picture with its glyph,
/// how far the check lies in from the picture's edges, and the room for what
/// stands at the title's end.
typedef _Sizes = ({
  double radius,
  double inset,
  double beside,
  double disc,
  double discGlyph,
  double film,
  double tick,
  double end,
});

const _Sizes _sizes = (
  radius: 16,
  inset: kEpisodeCardInset,
  beside: 12,
  disc: 32,
  discGlyph: 18,
  film: 24,
  tick: 6,
  // What is left of a target of 48 dp in the corner.
  end: 40,
);

/// The board's (`TV-details`).
final _Sizes _tvSizes = (
  radius: tvPx(24),
  inset: tvPx(12),
  beside: tvPx(18),
  disc: tvPx(56),
  discGlyph: tvPx(30),
  film: tvPx(40),
  tick: tvPx(9),
  // A ring, and a gap before it.
  end: tvPx(52),
);

_Sizes _sizesOf(NfTokens tokens) =>
    tokens.device == DeviceClass.tv ? _tvSizes : _sizes;

/// How high a card of one height is ([EpisodeCard.isLevel]) that has a title of
/// two lines, and under it as many as any of [looks] needs: one height for all
/// that show together, so a row is where it is computed to be, and nothing is
/// measured. There is always room for how an episode stands, so that a mark moves
/// no row.
///
/// The facts have two lines, for a large text or a narrow card, unless
/// [factsLines] says that they need one.
double levelEpisodeCardHeight(
  BuildContext context, {
  required Iterable<EpisodeLook> looks,
  required Size picture,
  int factsLines = 2,
}) {
  final type = context.nf.typography;
  final scaler = MediaQuery.textScalerOf(context);
  final title = scaledLineHeight(scaler, _titleStyle(type.body));
  final facts = scaledLineHeight(scaler, type.label);
  final line = scaledLineHeight(scaler, type.caption);
  final hasFacts = looks.any((it) => _factsAtFirst(it).facts != null);
  final hasTag = looks.any((it) => _factsAtFirst(it).tag != null);
  final hasText = looks.any((it) => it.text != null);
  final words =
      2 * title +
      (hasFacts || hasTag
          ? _between +
                math.max(
                  factsLines * facts + (hasTag ? 2 * _overTag(context) : 0),
                  hasTag ? NfBadge.heightOf(context) : 0,
                )
          : 0) +
      (hasText ? 2 : 1) * (_between + line);
  return math.max(picture.height, words) + 2 * _sizesOf(context.nf).inset;
}

/// How wide the facts of a card are that is [width] wide. Off a TV they stand
/// beside what is at its title's end, when it [hasEnd].
double episodeWordsWidth(
  BuildContext context,
  double width,
  Size picture, {
  bool hasEnd = false,
}) {
  final sizes = _sizesOf(context.nf);
  final end = hasEnd && context.nf.device != DeviceClass.tv ? sizes.end : 0;
  return math.max(
    0,
    width - 2 * sizes.inset - picture.width - sizes.beside - end,
  );
}

/// Whether the facts of every one of [looks] have room in one line, [width]
/// wide.
bool areFactsShort(
  BuildContext context,
  Iterable<EpisodeLook> looks,
  double width,
) {
  final style = _factsStyle(context.nf);
  return looks.every(
    (look) => switch (_factsAtFirst(look)) {
      (tag: _, facts: null) => true,
      (:final tag, :final facts?) =>
        textSizeOf(context, facts, style).width <=
            width - _tagWidth(context, tag),
    },
  );
}

/// The line of [look] that its card's height is for: what it had at first.
EpisodeFacts _factsAtFirst(EpisodeLook look) =>
    look.atFirst ?? (tag: look.tag, facts: look.facts);

/// The gap between an episode's tag and its facts.
double _afterTag(BuildContext context) => context.nf.spacing.s8;

/// What [tag] takes of the line it stands in, with the gap after it.
double _tagWidth(BuildContext context, String? tag) => tag == null
    ? 0
    : NfBadge.widthOf(context, tag, caps: false) + _afterTag(context);

/// How far the facts beside a tag lie under its top, so that their first line is in
/// the middle of it.
double _overTag(BuildContext context) => math.max(
  0,
  (NfBadge.heightOf(context) -
          scaledLineHeight(
            MediaQuery.textScalerOf(context),
            _factsStyle(context.nf),
          )) /
      2,
);

/// How far the focused title is drawn again beside itself, which makes it look
/// heavier and is no wider to the layout.
final Offset _heavier = Offset(tvPx(0.7), 0);

TextStyle _factsStyle(NfTokens tokens) => tokens.typography.label.copyWith(
  fontWeight: FontWeight.w400,
  color: tokens.colors.text2,
);

TextStyle _titleStyle(TextStyle body) =>
    body.copyWith(fontWeight: FontWeight.w600, height: 1.3);

/// One episode on a title page (plan 4C, Tasks 4C-2 and 4C-5): its picture, and
/// beside it what it is called, what is known of it, how it stands with the
/// person, and what happens in it. It knows no provider: [look] is all it shows.
///
/// ## What it shows
///
/// | It is | It has |
/// |---|---|
/// | untouched | nothing more |
/// | under way | "21 min left", and a bar along the picture's lower edge |
/// | watched | "Watched", its title quieter, the picture darker over a full bar |
/// | the last one watched | "Last watched" |
/// | not out yet | "Airs Oct 16, 2026", and a clock on the picture |
/// | the one Play plays | whatever else it is, a ground of its own and a play disc on the picture |
///
/// The line that says so takes the place of the text's last line, so a mark
/// changes no card's height where the text fills its lines, and off a TV a
/// season that nobody has begun has no empty lines in it (4C-R6). A TV's cards
/// always have its room ([levelEpisodeCardHeight]).
///
/// An episode that was sent without a picture has a film glyph. The season's or
/// the title's own is never put there: the same picture twenty times says
/// nothing. A picture is decoded at the size it is drawn, and what lies on it is
/// painted over it, with no layer of its own.
///
/// ## One button
///
/// A press anywhere on it plays it (4C-R7). A screen reader hears one button,
/// [EpisodeLook.spoken], and the text as its hint. While the person waits for
/// something that they asked of it ([EpisodeLook.isWaiting]), it is read again.
///
/// While the person selects episodes ([EpisodeLook.isTicked]) it has a check on
/// its picture's top corner, the ticked ones a ground in the accent too, and a
/// screen reader hears whether it is selected. Its play disc goes: a press ticks.
///
/// ## At its title's end
///
/// [end] stands in the card's top corner, over the card's own button and off a
/// TV a button itself. Its room is there with it, whatever it shows, and the text
/// under that has the card's whole width again. On a TV it is a part of the
/// card, and what it says is read with the card.
///
/// It asks for its menu ([onOptions]) as every card does: held, by a right
/// click, by the Menu key or Shift + F10, and off a TV by the ⋯ on its picture,
/// which shows under a pointer and with a keyboard's focus ([NfCardMore]).
///
/// ## On a TV
///
/// It fills the height it is given ([levelEpisodeCardHeight]), and lines that
/// aren't there leave their room at its foot, as off a TV with [isLevel]. The
/// focus is the kit's ring round the
/// picture alone, and the title at its brightest and a little heavier: by its ink
/// alone, so that no line breaks otherwise because of it.
///
/// ## Keys
///
/// Each part has a key named by the card's stop and the part: `.fill`,
/// `.picture`, `.disc`, `.title`, `.facts`, `.status`, `.text`.
class EpisodeCard extends StatelessWidget {
  const EpisodeCard({
    super.key,
    required this.look,
    required this.picture,
    required this.stopId,
    required this.order,
    required this.onPlay,
    this.onOptions,
    this.end,
    this.isLevel = false,
  });

  final EpisodeLook look;

  /// The size of its picture, 16:9.
  final Size picture;

  /// The id of its focus stop, and its place among the others.
  final String stopId;
  final int order;

  /// What a press does, or null for a card that can't be pressed: a remote and a
  /// keyboard come to it all the same, and hear why.
  final VoidCallback? onPlay;

  /// Opens its menu, where a pointer asked for it, or null by a key. Null for
  /// a card without one.
  final void Function(Offset? at)? onOptions;

  /// What stands at the end of its title's line, its download control, or null
  /// for a card without the room for one.
  final Widget? end;

  /// Whether it is as high as those round it ([levelEpisodeCardHeight]), and cuts
  /// its lines to that. On a TV it always is.
  final bool isLevel;

  Key _key(String part) => ValueKey<String>('$stopId.$part');

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final isTv = tokens.device == DeviceClass.tv;
    final button = NfInteractive(
      kind: isTv ? NfInteractionKind.artwork : NfInteractionKind.row,
      stopId: stopId,
      order: order,
      onTap: onPlay,
      off: onPlay == null,
      onOptions: onOptions,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(
          Radius.circular(_sizesOf(tokens).radius),
        ),
      ),
      semanticLabel: look.spoken,
      builder: (context, state) =>
          ExcludeSemantics(child: _face(context, state)),
    );
    // One node of the two: the button is one of its own, so what stands round it
    // would go to whatever holds the card, and nobody would hear it.
    final card = MergeSemantics(
      child: Semantics(
        hint: look.text,
        liveRegion: look.isWaiting,
        selected: look.isTicked,
        child: isTv ? _withEnd(button, inset: _tvSizes.inset) : button,
      ),
    );
    if (isTv) return card;
    final options = onOptions;
    final whole = _withEnd(card, inset: 0);
    return _KeptInSight(
      isTicked: look.isTicked,
      stopId: stopId,
      child: options == null
          ? whole
          : NfCardMore(
              label: AppLocalizations.of(context)!.moreOptions,
              onOptions: options,
              artWidth: picture.width,
              artInset: _sizes.inset,
              card: ({required pointer}) => whole,
            ),
    );
  }

  /// [card] with what stands at its title's end over it, [inset] in from its
  /// corner.
  Widget _withEnd(Widget card, {required double inset}) => switch (end) {
    null => card,
    final end => Stack(
      fit: StackFit.passthrough,
      children: [
        card,
        PositionedDirectional(top: inset, end: inset, child: end),
      ],
    ),
  };

  /// The card's face. Off a TV the kit's own ring and layer show its state, and
  /// only the quiet text gets lighter under a layer, to stay readable.
  Widget _face(BuildContext context, NfInteractionState state) {
    final tokens = context.nf;
    final isTv = tokens.device == DeviceClass.tv;
    final hasFocus = isTv && state.artworkRing;
    final sizes = _sizesOf(tokens);
    final colors = tokens.colors;
    final type = tokens.typography;
    final look = this.look;
    final title = inOwnDirection(context, look.title);
    final titleWay = NfOwnWay.of(context, title);
    final text = switch (look.text) {
      final text? => inOwnDirection(context, text),
      null => null,
    };
    final textWay = NfOwnWay.of(context, text ?? '');
    final status = _status(context);
    final isLevel = isTv || this.isLevel;
    final lines =
        (tokens.device == DeviceClass.phone && !isLevel ? 3 : 2) -
        (status == null ? 0 : 1);
    final isQuiet = look.standing is EpisodeWatched || onPlay == null;
    final fill = look.isTicked ?? false
        ? colors.accentTint
        : look.isPlays
        ? NfTintedGround.fillIn(context, colors.surface1)
        : null;
    // The lines that can stand beside it. A title of one line and the facts
    // under it reach past its foot, and so does a title of two.
    final room = EdgeInsetsDirectional.only(end: end == null ? 0 : sizes.end);
    Widget words(
      EpisodeFacts shown,
      int lines, {
      double gap = _between,
      int titleLines = 2,
    }) {
      final (:tag, :facts) = shown;
      final hasLine = tag != null || facts != null;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: gap,
        children: [
          Padding(
            padding: room,
            child: NfLettersFeet(
              child: Text(
                title,
                key: _key('title'),
                textDirection: titleWay.textDirection,
                textAlign: titleWay.textAlign,
                maxLines: titleLines,
                overflow: TextOverflow.ellipsis,
                style: _titleStyle(type.body).copyWith(
                  color: isQuiet && !hasFocus ? colors.text2 : colors.text1,
                  shadows: hasFocus
                      ? [Shadow(color: colors.text1, offset: _heavier)]
                      : null,
                ),
                strutStyle: isLevel ? lineStrut(_titleStyle(type.body)) : null,
              ),
            ),
          ),
          if (hasLine)
            Padding(
              padding: isTv ? EdgeInsets.zero : room,
              child: _factsLine(context, shown),
            ),
          if (status != null)
            Padding(
              padding: isTv || hasLine ? EdgeInsets.zero : room,
              child: status,
            ),
          if (text != null)
            Padding(
              padding: isTv || hasLine ? EdgeInsets.zero : room,
              child: NfLettersFeet(
                child: Text(
                  text,
                  key: _key('text'),
                  textDirection: textWay.textDirection,
                  textAlign: textWay.textAlign,
                  maxLines: lines,
                  overflow: TextOverflow.ellipsis,
                  style: type.caption.copyWith(
                    fontWeight: FontWeight.w400,
                    // The quietest ink reads on the page's colour, and
                    // not on a fill over it.
                    color: fill == null ? state.quietInk(colors) : colors.text2,
                  ),
                  strutStyle: isLevel ? lineStrut(type.caption) : null,
                ),
              ),
            ),
        ],
      );
    }

    return DecoratedBox(
      key: _key('fill'),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.all(Radius.circular(sizes.radius)),
      ),
      child: Padding(
        padding: EdgeInsetsDirectional.all(sizes.inset),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Picture(card: this, hasRing: hasFocus),
            SizedBox(width: sizes.beside),
            Expanded(
              // A level card has room for a title of two lines anyway.
              child:
                  look.atFirst == null && (isLevel || look.titleAtFirst == null)
                  ? words((tag: look.tag, facts: look.facts), lines)
                  : LayoutBuilder(
                      builder: (context, room) {
                        final late = _lateWords(context, room, lines);
                        return ConstrainedBox(
                          constraints: BoxConstraints(minHeight: late.high),
                          child: words(
                            late.shown,
                            late.lines,
                            gap: late.gap,
                            titleLines: late.titleLines,
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  /// The line under the title: the tag, and beside it the facts, on as many lines as
  /// they need, or two in a level card.
  Widget _factsLine(BuildContext context, EpisodeFacts shown) {
    final tokens = context.nf;
    final isLevel = this.isLevel || tokens.device == DeviceClass.tv;
    final (:tag, :facts) = shown;
    final words = facts == null
        ? null
        : NfLettersFeet(
            child: Text(
              inOwnDirection(context, facts),
              key: _key('facts'),
              maxLines: isLevel ? 2 : null,
              overflow: isLevel ? TextOverflow.ellipsis : null,
              style: _factsStyle(tokens),
              strutStyle: isLevel ? lineStrut(_factsStyle(tokens)) : null,
            ),
          );
    if (tag == null) return words!;
    final badge = NfBadge(
      key: _key('tag'),
      label: tag,
      tone: NfBadgeTone.outlined,
      caps: false,
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // On a narrow card in large text it is drawn smaller.
        if (words == null) Flexible(child: badge) else badge,
        if (words != null) ...[
          SizedBox(width: _afterTag(context)),
          Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: _overTag(context)),
              child: words,
            ),
          ),
        ],
      ],
    );
  }

  /// How the words lie where the score, the tag or the name has come after the card was
  /// there ([EpisodeLook.atFirst], [EpisodeLook.titleAtFirst]): the card stays exactly
  /// as `high` as it was. What came has the room beside the picture, else that of the
  /// last of the text's [lines], with the lines a little closer, and a name one line
  /// at least. Where that isn't enough the facts go on saying what they said.
  ({EpisodeFacts shown, int lines, double gap, double high, int titleLines})
  _lateWords(BuildContext context, BoxConstraints room, int lines) {
    final tokens = context.nf;
    final isTv = tokens.device == DeviceClass.tv;
    final isLevel = isTv || this.isLevel;
    final sizes = _sizesOf(tokens);
    final caption = tokens.typography.caption;
    final whole = room.maxWidth;
    final beside = whole - (end == null ? 0 : sizes.end);
    double heightOf(String text, TextStyle style, double width, int lines) =>
        textHeightOf(context, text, style, width, lines: lines);
    // The parts, one under the other, without what lies between them.
    List<double> partsOf(
      EpisodeFacts shown,
      int lines, {
      String? title,
      int titleLines = 2,
    }) {
      final (:tag, :facts) = shown;
      final hasLine = tag != null || facts != null;
      final width = isTv || hasLine ? whole : beside;
      final over = tag == null ? 0.0 : _overTag(context);
      return [
        heightOf(
          title ?? look.title,
          _titleStyle(tokens.typography.body),
          beside,
          titleLines,
        ),
        if (hasLine)
          math.max(
            tag == null ? 0 : NfBadge.heightOf(context),
            facts == null
                ? 0
                : 2 * over +
                      heightOf(
                        facts,
                        _factsStyle(tokens),
                        (isTv ? whole : beside) - _tagWidth(context, tag),
                        isLevel ? 2 : 99,
                      ),
          ),
        if (look.status case final status?)
          heightOf(status, _statusStyle(tokens), width, isLevel ? 1 : 3),
        if (look.text case final text?)
          heightOf(
            text,
            caption.copyWith(fontWeight: FontWeight.w400),
            width,
            lines,
          ),
      ];
    }

    final atFirst = _factsAtFirst(look);
    final shown = (tag: look.tag, facts: look.facts);
    final before = partsOf(atFirst, lines, title: look.titleAtFirst);
    final high = isLevel && room.hasBoundedHeight
        ? room.maxHeight
        : math.max(picture.height, before.sum + _between * (before.length - 1));
    final leastTitle = look.titleAtFirst == null ? 2 : 1;
    for (var titleLines = 2; titleLines >= leastTitle; titleLines--) {
      for (final left in {lines, math.max(1, lines - 1)}) {
        final parts = partsOf(shown, left, titleLines: titleLines);
        final spare = high - parts.sum;
        if (spare < 0) continue;
        return (
          shown: shown,
          lines: left,
          gap: parts.length == 1
              ? _between
              : math.min(_between, spare / (parts.length - 1)),
          high: high,
          titleLines: titleLines,
        );
      }
    }
    return (
      shown: atFirst,
      lines: lines,
      gap: _between,
      high: high,
      titleLines: leastTitle,
    );
  }

  /// The line that says how the episode stands is quiet: the bar on the picture
  /// says it too. What the person waits for is not.
  TextStyle _statusStyle(NfTokens tokens) => tokens.typography.caption.copyWith(
    fontWeight: look.isWaiting ? FontWeight.w600 : FontWeight.w500,
    color: look.isWaiting ? tokens.colors.text1 : tokens.colors.text2,
  );

  /// The line that says how the episode stands. Large text may take more of
  /// them: its end is the time that is left.
  Widget? _status(BuildContext context) {
    final words = look.status;
    if (words == null) return null;
    final tokens = context.nf;
    final isOneLine = isLevel || tokens.device == DeviceClass.tv;
    final style = _statusStyle(tokens);
    return NfLettersFeet(
      child: Text(
        inOwnDirection(context, words),
        key: _key('status'),
        maxLines: isOneLine ? 1 : 3,
        overflow: TextOverflow.ellipsis,
        style: style,
        strutStyle: isOneLine ? lineStrut(style) : null,
      ),
    );
  }
}

/// The place of a card with a picture of size [picture], while its episode
/// loads: still, grey, and no stop.
class EpisodePlace extends StatelessWidget {
  const EpisodePlace({super.key, required this.picture});

  final Size picture;

  @override
  Widget build(BuildContext context) {
    final sizes = _sizesOf(context.nf);
    final isTv = context.nf.device == DeviceClass.tv;
    return Padding(
      padding: EdgeInsetsDirectional.all(sizes.inset),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: sizes.beside,
        children: [
          NfSkeleton.box(width: picture.width, height: picture.height),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: isTv ? tvPx(12) : 8,
              children: [
                const NfSkeleton.text(width: double.infinity),
                NfSkeleton.text(width: isTv ? 60 : 96),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The picture of [card]'s episode, and what lies on it.
class _Picture extends StatelessWidget {
  const _Picture({required this.card, required this.hasRing});

  final EpisodeCard card;

  /// Whether the focus shows round it: on a TV.
  final bool hasRing;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final colors = tokens.colors;
    final sizes = _sizesOf(tokens);
    final corners = BorderRadius.all(Radius.circular(tokens.radii.card));
    final EpisodeCard(:look, picture: size) = card;
    final url = look.shown.posterUrl?.trim() ?? '';
    final standing = look.standing;
    final glyph = switch (standing) {
      _ when look.isPlays && look.isTicked == null => NfIcons.play,
      EpisodeUpcoming() => NfIcons.clock,
      _ => null,
    };
    final done = switch (standing) {
      EpisodeUnderWay(:final fraction) => fraction,
      EpisodeWatched() => 1.0,
      _ => null,
    };
    final picture = ClipRRect(
      key: card._key('picture'),
      borderRadius: corners,
      child: SizedBox.fromSize(
        size: size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            CustomPaint(
              foregroundPainter: _Over(
                tokens: tokens,
                wash: standing is EpisodeWatched
                    ? colors.base.withValues(alpha: 0.4)
                    : null,
                done: done,
                direction: Directionality.of(context),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (url.isEmpty)
                    Positioned.fill(
                      child: ColoredBox(
                        color: NfTintedGround.fillIn(context, colors.surface3),
                        child: glyph == null
                            ? Icon(
                                NfIcons.film,
                                size: sizes.film,
                                color: colors.text2,
                              )
                            : null,
                      ),
                    )
                  else
                    NfArtwork(
                      url: url,
                      kind: ArtworkKind.still,
                      width: size.width,
                      height: size.height,
                      headers: look.shown.headers,
                      marksFailure: glyph == null,
                    ),
                  if (glyph != null)
                    DecoratedBox(
                      key: card._key('disc'),
                      decoration: BoxDecoration(
                        color: colors.base.withValues(alpha: 0.6),
                        shape: BoxShape.circle,
                      ),
                      child: SizedBox.square(
                        dimension: sizes.disc,
                        child: Icon(
                          glyph,
                          size: sizes.discGlyph,
                          color: colors.text1,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (look.isTicked case final isTicked?)
              PositionedDirectional(
                top: sizes.tick,
                start: sizes.tick,
                child: _Tick(key: card._key('tick'), isTicked: isTicked),
              ),
          ],
        ),
      ),
    );
    if (tokens.device != DeviceClass.tv) return picture;
    return NfFocusRing(
      visible: hasRing,
      shape: RoundedRectangleBorder(borderRadius: corners),
      placement: NfRingPlacement.artwork,
      child: picture,
    );
  }
}

/// The check on a picture's corner, on a ground of its own: the picture under it
/// may have any colour.
class _Tick extends StatelessWidget {
  const _Tick({super.key, required this.isTicked});

  final bool isTicked;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: context.nf.colors.base.withValues(alpha: 0.6),
      shape: BoxShape.circle,
    ),
    child: NfCheck(value: isTicked ? NfCheckValue.on : NfCheckValue.off),
  );
}

/// What lies over a picture: the wash of a watched episode, and the bar.
class _Over extends CustomPainter {
  const _Over({
    required this.tokens,
    required this.wash,
    required this.done,
    required this.direction,
  });

  final NfTokens tokens;

  /// Darkens the whole picture, or null.
  final Color? wash;

  /// How far the episode is, 0 to 1, or null for no bar.
  final double? done;

  /// Where the bar starts: at the right where people read that way.
  final TextDirection direction;

  @override
  void paint(Canvas canvas, Size size) {
    if (wash case final wash?) {
      canvas.drawRect(Offset.zero & size, Paint()..color = wash);
    }
    final done = this.done;
    if (done == null) return;
    NfProgressBar.paintOnArt(
      canvas,
      size,
      value: done,
      height: tokens.sizes.cardBar,
      least: tokens.radii.card,
      track: tokens.colors.barTrackArt,
      fill: tokens.colors.accent,
      direction: direction,
    );
  }

  @override
  bool shouldRepaint(_Over old) =>
      old.tokens != tokens ||
      old.wash != wash ||
      old.done != done ||
      old.direction != direction;
}

/// Keeps a card in sight as selecting begins: a bar comes at the window's bottom
/// then, and what stood there is under its edge. It is the card that it began
/// with, or the one that has the focus.
class _KeptInSight extends StatefulWidget {
  const _KeptInSight({
    required this.isTicked,
    required this.stopId,
    required this.child,
  });

  /// [EpisodeLook.isTicked].
  final bool? isTicked;
  final String stopId;
  final Widget child;

  @override
  State<_KeptInSight> createState() => _KeptInSightState();
}

class _KeptInSightState extends State<_KeptInSight> {
  @override
  void didUpdateWidget(_KeptInSight old) {
    super.didUpdateWidget(old);
    final isTicked = widget.isTicked;
    if (old.isTicked != null || isTicked == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !isTicked &&
              stopIdOf(FocusManager.instance.primaryFocus) != widget.stopId) {
        return;
      }
      ScrollReveal.reveal(
        context,
        RevealPolicy.nearPageStart(context.nf.spacing.s8),
        animate: !reduceMotionOf(context),
      );
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
