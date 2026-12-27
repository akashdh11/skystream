import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        ArtworkKind,
        NfArtwork,
        NfCellRow,
        NfContext,
        NfFitLine,
        NfFocusRing,
        NfIcons,
        NfInteractionKind,
        NfInteractive,
        NfLettersFeet,
        NfOwnWay,
        NfRingPlacement,
        NfWholeWords;
import 'package:skystream/common/l10n/names_in_a_row.dart';
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/widgets/scaled_line_height.dart';
import 'package:skystream/features/title/domain/title_extras.dart';
import 'package:skystream/features/title/presentation/first_picture.dart';
import 'package:skystream/features/title/presentation/title_section.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Who is in the title: a row of [people], each a round picture over a name, a
/// part and, for a character, who speaks it (plan 4C, Task 4C-4).
///
/// Nothing in it can be pressed, so it is no stop; but on a TV a row that runs
/// over is one, or nobody would see its end (TVN-19): each person is then a stop
/// `title-cast.<index>`, and OK does nothing there. A screen reader hears a person
/// as one: "Mara Sol, Ren".
class TitleCast extends StatelessWidget {
  const TitleCast({
    super.key,
    required this.people,
    required this.sizes,
    required this.inset,
  });

  /// At least one.
  final List<CastPerson> people;
  final TitleRowSizes sizes;

  /// What the window keeps free at its sides ([TitleSection.inset]).
  final EdgeInsetsDirectional inset;

  /// Whether [people] are shown as pictures. Where the first one has none, the
  /// others seldom have, and the cast is a line of names ([TitleCastLine]).
  static bool hasPictures(List<CastPerson> people) =>
      people.first.picture != null;

  /// Whether a TV's keys go into the row of [people]: only when it is longer than
  /// the page, which is as wide as the window.
  static bool isBand(
    BuildContext context,
    List<CastPerson> people,
    TitleRowSizes sizes,
    EdgeInsetsDirectional inset,
  ) =>
      sizes == TitleRowSizes.tv &&
      hasPictures(people) &&
      people.length * (sizes.person + sizes.gap) - sizes.gap >
          MediaQuery.sizeOf(context).width -
              inset.horizontal -
              2 * context.nf.spacing.gutter;

  /// How wide a person is: wider in large text, up to half again, or most names
  /// would be drawn smaller for want of room, each by a share of its own.
  static double _widthOf(BuildContext context, TitleRowSizes sizes) {
    final size = context.nf.typography.label.fontSize!;
    final grown = MediaQuery.textScalerOf(context).scale(size) / size;
    return sizes.person * grown.clamp(1, 1.5);
  }

  /// How high the section is.
  static double heightOf(
    BuildContext context,
    List<CastPerson> people,
    TitleRowSizes sizes,
  ) => TitleSection.heightOf(context, _rowOf(context, people, sizes));

  /// How many lines a part may have: in large text a second one, which it needs
  /// there more often than not.
  static int _roleLinesOf(BuildContext context) =>
      context.nf.typography.isLarge(MediaQuery.textScalerOf(context)) ? 2 : 1;

  /// How high the section is for people who aren't known yet, each with a part
  /// and, with [hasVoices], with who speaks it.
  static double placeOf(
    BuildContext context,
    TitleRowSizes sizes, {
    required bool hasVoices,
  }) => TitleSection.heightOf(
    context,
    _cellOf(context, sizes, hasRoles: true, hasVoices: hasVoices),
  );

  /// A row holds the longest cell there can be: a name on two lines, and what any
  /// of [people] has under it.
  static double _rowOf(
    BuildContext context,
    List<CastPerson> people,
    TitleRowSizes sizes,
  ) => _cellOf(
    context,
    sizes,
    hasRoles: people.any((person) => person.role != null),
    hasVoices: people.any((person) => person.voice != null),
  );

  static double _cellOf(
    BuildContext context,
    TitleRowSizes sizes, {
    required bool hasRoles,
    required bool hasVoices,
  }) {
    final tokens = context.nf;
    final scaler = MediaQuery.textScalerOf(context);
    final name = scaledLineHeight(scaler, tokens.typography.label);
    final under = scaledLineHeight(scaler, tokens.typography.caption);
    return sizes.circle +
        tokens.spacing.s8 +
        2 * name +
        (hasRoles ? _roleLinesOf(context) * under : 0) +
        (hasVoices ? under : 0);
  }

  @override
  Widget build(BuildContext context) {
    final isBand = TitleCast.isBand(context, people, sizes, inset);
    return TitleSection(
      heading: AppLocalizations.of(context)!.titleCast,
      inset: inset,
      row: NfCellRow(
        id: 'title-cast',
        itemCount: people.length,
        cellWidth: _widthOf(context, sizes),
        height: _rowOf(context, people, sizes),
        gap: sizes.gap,
        arrowsOn: sizes.circle,
        inset: inset,
        itemBuilder: (context, i) {
          final person = people[i];
          final says = [
            person.name,
            ?person.role,
            if (person.voice case final voice?)
              AppLocalizations.of(context)!.titleCastVoice(voice),
          ].join(', ');
          return isBand
              ? NfInteractive(
                  kind: NfInteractionKind.artwork,
                  stopId: 'title-cast.$i',
                  order: i,
                  semanticLabel: says,
                  builder: (_, state) => ExcludeSemantics(
                    child: _Person(
                      person,
                      circle: sizes.circle,
                      hasRing: state.artworkRing,
                    ),
                  ),
                )
              : Semantics(
                  container: true,
                  label: says,
                  excludeSemantics: true,
                  child: _Person(person, circle: sizes.circle),
                );
        },
      ),
    );
  }
}

class _Person extends StatelessWidget {
  const _Person(this.person, {required this.circle, this.hasRing = false});

  final CastPerson person;
  final double circle;

  /// Whether the picture has the ring of the focus.
  final bool hasRing;

  @override
  Widget build(BuildContext context) {
    final CastPerson(:name, :role, :voice, :picture) = person;
    final shownName = inOwnDirection(context, name);
    final shownRole = inOwnDirection(context, role ?? '');
    final shownVoice = inOwnDirection(context, voice ?? '');
    final tokens = context.nf;
    final colors = tokens.colors;
    final type = tokens.typography;
    final under = type.caption.copyWith(color: colors.text2);
    return Column(
      children: [
        NfFocusRing(
          visible: hasRing,
          shape: const CircleBorder(),
          placement: NfRingPlacement.artwork,
          child: ClipOval(
            child: SizedBox.square(
              dimension: circle,
              child: FirstPicture(
                [
                  if (picture != null)
                    (url: picture, kind: ArtworkKind.avatar, headers: null),
                ],
                builder: (picture, onFailed) => picture == null
                    ? ColoredBox(
                        color: colors.surface3,
                        child: Icon(
                          NfIcons.person,
                          size: circle / 2,
                          color: colors.text2,
                        ),
                      )
                    // The face is in the upper part of a portrait.
                    : NfArtwork(
                        url: picture.url,
                        kind: picture.kind,
                        width: circle,
                        height: circle,
                        alignment: Alignment.topCenter,
                        marksFailure: false,
                        onFailed: onFailed,
                      ),
              ),
            ),
          ),
        ),
        SizedBox(height: tokens.spacing.s8),
        NfWholeWords(
          texts: [(name, type.label)],
          lines: 2,
          builder: (scaler) => NfLettersFeet(
            child: Text(
              shownName,
              textDirection: NfOwnWay.of(context, shownName).textDirection,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: type.label.copyWith(color: colors.text1),
              strutStyle: lineStrut(type.label),
              textScaler: scaler,
            ),
          ),
        ),
        // In large text both are drawn smaller before they are cut.
        if (role != null)
          if (TitleCast._roleLinesOf(context) case final lines when lines > 1)
            NfWholeWords(
              texts: [(role, under)],
              lines: lines,
              builder: (scaler) => NfLettersFeet(
                child: Text(
                  shownRole,
                  textDirection: NfOwnWay.of(context, shownRole).textDirection,
                  textAlign: TextAlign.center,
                  maxLines: lines,
                  overflow: TextOverflow.ellipsis,
                  style: under,
                  strutStyle: lineStrut(under),
                  textScaler: scaler,
                ),
              ),
            )
          else
            NfFitLine.label(
              context,
              under,
              Text(
                shownRole,
                textDirection: NfOwnWay.of(context, shownRole).textDirection,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: under,
                strutStyle: lineStrut(under),
              ),
            ),
        if (voice != null)
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: tokens.spacing.s4,
            children: [
              Icon(NfIcons.mic, size: under.fontSize, color: colors.text2),
              Flexible(
                child: NfFitLine.label(
                  context,
                  under,
                  Text(
                    shownVoice,
                    textDirection: NfOwnWay.of(
                      context,
                      shownVoice,
                    ).textDirection,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: under,
                    strutStyle: lineStrut(under),
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }
}

/// Who is in the title, in one text without a heading: "Cast: Mara Sol, Dev
/// Kapoor, Rhea Ng", for people without pictures ([TitleCast.hasPictures]).
class TitleCastLine extends StatelessWidget {
  const TitleCastLine({super.key, required this.people, required this.inset});

  final List<CastPerson> people;

  /// What the window keeps free at its sides ([TitleSection.inset]).
  final EdgeInsetsDirectional inset;

  /// How wide the text is at the most, as the title's own text is.
  static const double _textWidth = 700;

  /// Names past this many are never seen in three lines, nor worth hearing.
  static const int _most = 60;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: inset.add(
        EdgeInsetsDirectional.symmetric(horizontal: tokens.spacing.gutter),
      ),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _textWidth),
          child: Text(
            l10n.castLine(
              namesInARow(l10n, [
                for (final person in people.take(_most))
                  inOwnDirection(context, person.name),
              ]),
            ),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: tokens.typography.body.copyWith(color: tokens.colors.text2),
          ),
        ),
      ),
    );
  }
}
