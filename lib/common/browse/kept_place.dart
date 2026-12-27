/// The place a card keeps when the list it is in is replaced in place (plan
/// 3E, Ruling 3E-4; the owner's decision of 2026-11-25): a grid's stale list
/// replaced by its background refresh, or one of Home's rails as its section
/// lands live.
library;

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:sky_core/sky_core.dart' show TitleTarget;
import 'package:skystream/common/browse/browse_item.dart';

/// Where the card at [index] of [before] goes in [after], the list that
/// replaced it in place (Ruling 3E-4):
/// - the first index of [after] whose title is the card's ([sameTitleOf]):
///   the owner's "keeps the place when the card is still there";
/// - else [index] itself when [after] is that long: the card now at that
///   place;
/// - else null, and the caller takes the first card.
///
/// Null too for an [index] outside [before]. A grid's and a rail's stops are
/// ids by index (`<group>.<index>`), so the card now at a place is the same
/// stop, and focus moves to `<group>.<place>`, or `<group>.0` for null.
int? keptPlaceOf(List<BrowseItem> before, List<BrowseItem> after, int index) {
  if (index < 0 || index >= before.length) return null;
  final title = before[index].target;
  final moved = after.indexWhere((item) => sameTitleOf(item.target, title));
  if (moved >= 0) return moved;
  return index < after.length ? index : null;
}

/// Whether [a] and [b] name the same title: of one kind and one identity,
/// whatever a listing calls it (Ruling 3E-4).
///
/// It compares the two targets' queries (`TitleTarget.toQuery`) without their
/// `name`, so a title its listing renamed is still the same, and two of one
/// name at two addresses, or of two kinds, are not. A query is what a
/// target's page is found again by, so it holds the target's whole identity.
bool sameTitleOf(TitleTarget a, TitleTarget b) =>
    mapEquals(_identityOf(a), _identityOf(b));

/// The title [target] names, as one word to keep in a set: the same for two
/// targets just when [sameTitleOf] says they name one title. It holds what
/// the target's query does, so it is never shown nor logged.
String titleIdOf(TitleTarget target) => [
  // Each value with its length, so that none runs into the next key.
  for (final MapEntry(:key, :value) in _identityOf(target).entries)
    '$key ${value.length} $value',
].join(' ');

/// [target]'s query without its `name`.
Map<String, String> _identityOf(TitleTarget target) => {
  for (final MapEntry(:key, :value) in target.toQuery().entries)
    if (key != 'name') key: value,
};
