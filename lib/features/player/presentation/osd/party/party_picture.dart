import 'package:flutter/painting.dart';
import 'package:nightfall/nightfall.dart' show NfSpacing;
import 'package:sky_player_mpv/osd.dart';

import '../../../../../common/playback/window_party.dart';
import '../../../../../l10n/generated/app_localizations.dart';
import '../osd_look.dart';
import '../osd_parts.dart';
import '../panel/panel_pen.dart' show PanelBlock, PanelSpinner;
import '../panel/panel_sheet.dart';
import '../tip_scene.dart' show tipScene;
import 'party_pen.dart';
import 'party_scroll.dart';
import 'party_stop.dart';

/// What somebody has done to the panel so far.
typedef PartyHand = ({
  OsdTouch touch,

  /// Where the keys are, whether that shows or not: a line to type into is ready
  /// from the start. Null while they are the film's.
  PartyStop? spot,
  OsdTextEditing ownName,
  OsdTextEditing message,
  PartyScroll scroll,
  ChatScroll chats,
});

/// The party's panel as it was drawn: what turns there has a layer of its own.
typedef PartyPicture = ({
  OsdScene scene,

  /// What scrolls, in dp, and the same in pixels.
  Rect list,
  Rect clip,
  List<PanelSpinner> spinners,
});

/// The part of the panel that is under all others.
const partyGround = 'party.ground';

/// Draws [page] of the party's panel on [sheet].
PartyPicture drawParty(
  OsdLook look,
  PanelSheet sheet,
  AppLocalizations l10n, {
  required PartyPage page,
  required PartyBoard board,
  required PartyHand hand,
  required String? Function(String id) nameOf,
}) {
  final inner = sheet.inner;
  final spacing = NfSpacing.forDevice(look.metrics.device);
  final pens = <PartyPen>[];
  PartyPen inset(double by) {
    final pen = PartyPen(
      look,
      l10n,
      touch: hand.touch,
      metrics: sheet.metrics,
      width: inner.width - 2 * by,
    );
    pens.add(pen);
    return pen;
  }

  bool isAt(PartyStop stop) => hand.spot == stop;
  final side = sheet.metrics.side;
  // Over and under what scrolls.
  final margin = spacing.s8;
  final hasBack = page == PartyPage.people && board.stand != PartyStand.coming;
  final whole = inset(0);
  final head = whole.head(
    hasBack ? l10n.partyHere : l10n.watchParty,
    hasBack: hasBack,
    code: page == PartyPage.chat ? board.code : null,
  );
  final under = <OsdPart>[...head.draw(inner.topLeft)];
  var top = inner.top + head.height;
  // What a TV's edge covers below.
  var bottom =
      inner.bottom - sheet.metrics.rows.bottom + sheet.metrics.rows.top;
  final listParts = <OsdPart>[];
  late final Rect list;

  switch (page) {
    case PartyPage.chat:
      final faces = whole.faces(board.people);
      under.addAll(faces.draw(Offset(inner.left, top)));
      top += faces.height;

      final edge = spacing.s12;
      final pen = inset(side);
      final writing = pen.writing(
        hand.message,
        isFocused: isAt(PartyStop.message),
      );
      bottom -= writing.height + edge;
      under.addAll(writing.draw(Offset(inner.left + side, bottom)));
      bottom -= edge;

      if (board.stand == PartyStand.lost) {
        final again = pen.again();
        bottom -= again.height;
        under.addAll(again.draw(Offset(inner.left + side, bottom)));
      }
      list = Rect.fromLTRB(inner.left, top, inner.right, bottom);
      if (list.height <= 0) break;
      final chats = board.chats;
      if (chats.isEmpty) {
        final none = pen.noMessages();
        final free = (list.height - none.height) / 2;
        listParts.addAll(none.draw(Offset(inner.left + side, top + free)));
        break;
      }
      final shown = hand.chats.lay(
        chats,
        room: list.height,
        margin: margin,
        blockOf: (i) =>
            pen.message(chats[i], before: i == 0 ? null : chats[i - 1]),
      );
      for (final (block, y) in shown) {
        listParts.addAll(block.draw(Offset(inner.left + side, top + y)));
      }
    case PartyPage.start || PartyPage.people:
      final pen = inset(side);
      list = Rect.fromLTRB(inner.left, top, inner.right, bottom);
      if (list.height <= 0) break;
      final gap = (null, PanelBlock.gap(spacing.s16));
      final blocks = page == PartyPage.start
          ? [
              if (board.word case final word?) ...[(null, pen.word(word)), gap],
              (null, pen.about()),
              gap,
              (
                PartyStop.ownName,
                pen.nameField(hand.ownName, isFocused: isAt(PartyStop.ownName)),
              ),
              gap,
              (PartyStop.start, pen.startButton()),
            ]
          : [
              (
                PartyStop.code,
                PanelBlock.column([
                  pen.caption(l10n.partyCode),
                  pen.code(board.code),
                ]),
              ),
              gap,
              if (board.people.isNotEmpty) ...[
                (null, pen.caption(l10n.partyHere)),
                (null, pen.people(board.people)),
              ],
              gap,
              ...pen.rights(everyone: board.everyone),
            ];
      final over = page == PartyPage.start ? 0.0 : margin;
      var y =
          top + over + hand.scroll.lay(blocks, room: list.height, margin: over);
      for (final (_, block) in blocks) {
        if (y < list.bottom && y + block.height > list.top) {
          listParts.addAll(block.draw(Offset(inner.left + side, y)));
        }
        y += block.height;
      }
  }

  final named = hand.touch.named;
  final glyph = named == null
      ? null
      : pens.map((pen) => pen.icons[named]).nonNulls.firstOrNull;
  return (
    scene: OsdScene([
      ...sheet.draw(partyGround),
      OsdGroup(listParts, clip: look.rect(list)),
      ...under,
      if (glyph != null) ...tipScene(look, nameOf(named!)!, glyph).children,
    ]),
    list: list,
    clip: look.rect(list),
    spinners: [for (final pen in pens) ...pen.spinners],
  );
}
