import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:flutter/widgets.dart' show IconData;
import 'package:nightfall/nightfall.dart' show NfIcons;

import '../../../../common/sources/quiet_line.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../../application/panel_data.dart';
import 'player_shortcuts.dart' show PlayerKey;

export '../../../../common/sources/quiet_line.dart';
export '../../application/panel_data.dart' show PanelData, PlayerPanelTab;

/// The keys that stay the film's while the options panel has the focus.
const Set<PlayerKey> filmKeysInPanel = {
  PlayerKey.playPause,
  PlayerKey.play,
  PlayerKey.pause,
  PlayerKey.fastForward,
  PlayerKey.rewind,
};

// ------------------------------------------------------------------- the tabs

/// One tab of the options panel.
@immutable
final class PanelTab {
  const PanelTab(this.id, this.label);

  /// Those there are for [data], in their order.
  static List<PanelTab> of(PanelData data, AppLocalizations l10n) {
    final there = data.tabs;
    return [
      for (final tab in PlayerPanelTab.values)
        if (there.contains(tab)) PanelTab(tab, labelOf(tab, l10n)),
    ];
  }

  static String labelOf(PlayerPanelTab tab, AppLocalizations l10n) =>
      switch (tab) {
        PlayerPanelTab.sources => l10n.sources,
        PlayerPanelTab.quality => l10n.playerQuality,
        PlayerPanelTab.audio => l10n.audio,
        PlayerPanelTab.subtitles => l10n.subtitles,
        PlayerPanelTab.episodes => l10n.episodes,
        PlayerPanelTab.files => l10n.playerFiles,
      };

  final PlayerPanelTab id;
  final String label;

  @override
  bool operator ==(Object other) =>
      other is PanelTab && other.id == id && other.label == label;

  @override
  int get hashCode => Object.hash(id, label);

  @override
  String toString() => 'PanelTab(${id.name}, $label)';
}

/// The tab the person chose last.
final class PanelMemory {
  /// Every player's, for as long as the app runs.
  static final PanelMemory app = PanelMemory();

  PlayerPanelTab? last;
}

/// The tab a panel opens on, of those that are [there]: the one that was
/// [asked] for, else the one the person chose [last], else Sources, else Audio.
PlayerPanelTab tabToOpen(
  Set<PlayerPanelTab> there, {
  PlayerPanelTab? asked,
  PlayerPanelTab? last,
}) => [
  ?asked,
  ?last,
  PlayerPanelTab.sources,
  PlayerPanelTab.audio,
].firstWhere(there.contains, orElse: () => _first(there));

PlayerPanelTab _first(Set<PlayerPanelTab> there) => PlayerPanelTab.values
    .firstWhere(there.contains, orElse: () => PlayerPanelTab.audio);

/// Which tab a panel shows from its opening to its end.
final class PanelTabChoice {
  PanelTabChoice(
    Set<PlayerPanelTab> there, {
    PlayerPanelTab? asked,
    required this.memory,
  }) : _own = tabToOpen(there, asked: asked, last: memory.last);

  final PanelMemory memory;

  /// The person's: the one the panel opened on, or the one they chose since.
  PlayerPanelTab _own;

  /// The tab to show while [there] are these. When the person's goes, it is the
  /// first that is left, and theirs again as soon as it is back.
  PlayerPanelTab shownOf(Set<PlayerPanelTab> there) =>
      there.contains(_own) ? _own : _first(there);

  /// The person chose [tab]. Only that is remembered: a tab that a button asked
  /// for is not.
  void choose(PlayerPanelTab tab) => memory.last = _own = tab;
}

// ----------------------------------------------------------- what a tab shows

/// What a tab or a page of the panel shows: [sections], one under the other.
///
/// [V] is what its rows can ask for: a sealed type of the tab's own, so that a
/// press is told as a value and never as a callback.
@immutable
final class PanelContent<V extends Object> {
  const PanelContent(this.sections, {this.entry});

  final List<PanelSection<V>> sections;

  /// The [PanelRow.id] of the row it opens on, where the focus comes in. Null
  /// for the one that is chosen, else the first.
  final String? entry;

  /// The rows of all sections: where the focus can be.
  Iterable<PanelRow<V>> get rows => sections.expand((section) => section.rows);

  /// The row it opens on. Null while there is none.
  PanelRow<V>? get entryRow {
    PanelRow<V>? chosen, first;
    for (final row in rows) {
      if (row.id == entry) return row;
      first ??= row;
      if (row.isChosen) chosen ??= row;
    }
    return chosen ?? first;
  }

  @override
  bool operator ==(Object other) =>
      other is PanelContent<V> &&
      other.entry == entry &&
      listEquals(other.sections, sections);

  @override
  int get hashCode => Object.hash(entry, Object.hashAll(sections));
}

/// Some rows, with what stands over them: the [caption], then the [notes], then
/// the [blank].
@immutable
final class PanelSection<V extends Object> {
  const PanelSection({
    this.caption,
    this.notes = const [],
    this.blank,
    this.rows = const [],
  });

  /// The heading of the group.
  final String? caption;
  final List<PanelNote> notes;

  /// What is said where the section would have more: that there is nothing, that
  /// it is being read, or that it couldn't be. What helps then is a row under
  /// it, "Retry" say.
  final PanelBlank? blank;

  /// While they are read again they stay, and the row that asked for it is
  /// [PanelOption.busy]: a list that goes takes the focus with it.
  final List<PanelRow<V>> rows;

  @override
  bool operator ==(Object other) =>
      other is PanelSection<V> &&
      other.caption == caption &&
      other.blank == blank &&
      listEquals(other.notes, notes) &&
      listEquals(other.rows, rows);

  @override
  int get hashCode =>
      Object.hash(caption, blank, Object.hashAll(notes), Object.hashAll(rows));
}

/// A line that explains.
@immutable
final class PanelNote {
  const PanelNote(this.text, {this.icon = NfIcons.info});

  final String text;
  final IconData icon;

  @override
  bool operator ==(Object other) =>
      other is PanelNote && other.text == text && other.icon == icon;

  @override
  int get hashCode => Object.hash(text, icon);
}

/// What stands in the place of rows.
@immutable
final class PanelBlank {
  /// There is nothing.
  const PanelBlank.empty(String this.text, {required IconData this.icon})
    : failed = false;

  /// It couldn't be read.
  const PanelBlank.failed(String this.text, {this.icon = NfIcons.alert})
    : failed = true;

  /// It is being read.
  const PanelBlank.reading() : text = null, icon = null, failed = false;

  /// Null while it is being read.
  final String? text;
  final IconData? icon;
  final bool failed;

  bool get isReading => text == null;

  @override
  bool operator ==(Object other) =>
      other is PanelBlank &&
      other.text == text &&
      other.icon == icon &&
      other.failed == failed;

  @override
  int get hashCode => Object.hash(text, icon, failed);
}

// ------------------------------------------------------------------- the rows

/// One row: a stop of the focus.
@immutable
sealed class PanelRow<V extends Object> {
  const PanelRow({required this.id, this.does});

  /// The [id] of the row that reads a list again which came with nothing. Once
  /// there is something it goes, and the focus on it comes to the row that is on.
  static const String retry = 'retry';

  /// What it is known by while others come and go: no other row of the list has
  /// it. The focus and the keys go by it, so it is no place in a list.
  final String id;

  /// What a press asks for. With null it can't be pressed, and the focus comes
  /// to it all the same.
  final V? does;

  /// Whether it is the one that holds now, which the list opens on.
  bool get isChosen;

  List<Object?> get _fields;

  @override
  bool operator ==(Object other) =>
      other is PanelRow<V> &&
      other.runtimeType == runtimeType &&
      other.id == id &&
      other.does == does &&
      listEquals(other._fields, _fields);

  @override
  int get hashCode =>
      Object.hash(runtimeType, id, does, Object.hashAll(_fields));

  @override
  String toString() => '$runtimeType($id, $does, $_fields)';
}

/// A row that is chosen, opens a page or does something.
///
/// It is a name with one [quiet] line under it. At its end stands the spinner while
/// it is [busy], else the tick when it is [chosen], else what points to the page
/// that it [opens], with its [value] ahead of that. An [icon] ahead of the name is
/// for what does something, and no choice has one.
final class PanelOption<V extends Object> extends PanelRow<V> {
  const PanelOption({
    required super.id,
    required super.does,
    required this.title,
    this.line,
    this.failed = false,
    this.icon,
    this.chosen,
    this.toggled,
    this.busy = false,
    this.tags = const [],
    this.opens = false,
  }) : assert(chosen == null || toggled == null, 'a choice is no switch');

  final String title;

  /// A second line: a codec, a value, "Loading…".
  final String? line;

  /// Whether [line] says that something went wrong.
  final bool failed;
  final IconData? icon;

  /// Whether it is the one of several that holds now. Null for a row that is no
  /// choice.
  final bool? chosen;

  /// Whether it is on, for a row that is a switch: its state stands at its end,
  /// and its [line] says nothing else. Null for every other row.
  final bool? toggled;

  /// Whether it waits for what a press began. It takes no other until then.
  final bool busy;
  final List<PanelTag> tags;

  /// Whether a press opens a page, which its end points to.
  final bool opens;

  /// What the page that it [opens] is set to: "White, 22".
  String? get value => opens && !failed ? line : null;

  /// The line under the name: the [line] that is no [value], and the [tags]. Null
  /// where there is nothing to say.
  QuietLine? get quiet => _quietOf(
    value == null ? line : null,
    tags,
    failed: failed,
    // A sentence has room for all of it.
    most: failed || toggled != null ? 2 : 1,
  );

  /// A switch that is on counts too, for a drawing that has no switch.
  @override
  bool get isChosen => chosen ?? toggled ?? false;

  @override
  List<Object?> get _fields => [
    title,
    line,
    failed,
    icon,
    chosen,
    toggled,
    busy,
    opens,
    ...tags,
  ];
}

/// A row with a value that goes up and down by steps, such as a delay.
///
/// A remote and a keyboard change it with ← and →. A finger and a mouse have −
/// and + in the row and, while [canReset], a button that takes it back. OK asks
/// for [does]: on a TV the page with the same row and "Reset", and nothing that
/// throws a value away.
final class PanelStepper<V extends Object> extends PanelRow<V> {
  const PanelStepper({
    required super.id,
    super.does,
    required this.title,
    this.line,
    required this.value,
    this.less,
    this.more,
    this.widest = const [],
    this.canReset = false,
  });

  final String title;
  final String? line;

  /// The value in words, and what it would be one step on: null where there is
  /// no more that way. A screen reader says them.
  final String value;
  final String? less;
  final String? more;

  /// The longest texts that [value] can be, so that nothing moves as it changes.
  /// Without them, or with a longer value, a step can move the buttons.
  final List<String> widest;
  final bool canReset;

  @override
  bool get isChosen => false;

  @override
  List<Object?> get _fields => [
    title,
    line,
    value,
    less,
    more,
    canReset,
    ...widest,
  ];
}

/// Which way a [PanelStepper] goes.
enum PanelStep { less, more, reset }

/// An episode, with a picture of it.
final class PanelEpisode<V extends Object> extends PanelRow<V> {
  const PanelEpisode({
    required super.id,
    required super.does,
    required this.title,
    this.line,
    this.aired,
    this.still,
    this.playing = false,
    this.watched = false,
    this.progress,
    this.tags = const [],
  });

  /// Its number and its name.
  final String title;

  /// How long it is, or how much of it is left, and ahead of that the day one airs
  /// that isn't out yet.
  final String? line;

  /// The day it aired, which comes last: people choose by it the least.
  final String? aired;

  /// The address of its picture.
  final String? still;
  final bool playing;
  final bool watched;

  /// How much of it has been seen, 0 to 1. Null where no bar is to show.
  final double? progress;
  final List<PanelTag> tags;

  /// The line under the name. Without a picture ([hasPicture]) it says too what
  /// that shows of it. The day goes where the minutes that are left stand: a TV's row
  /// has no room for both.
  QuietLine? quiet({bool hasPicture = true}) => _quietOf(line, [
    for (final tag in tags)
      if (!hasPicture || !tag.isOnPicture) tag,
    if (aired case final aired? when progress == null || line == null)
      PanelTag(aired),
  ]);

  @override
  bool get isChosen => playing;

  @override
  List<Object?> get _fields => [
    title,
    line,
    aired,
    still,
    playing,
    watched,
    progress,
    ...tags,
  ];
}

/// [line] and [tags] as one line. That a row is on now its tick says already, so
/// only a screen reader hears it.
QuietLine? _quietOf(
  String? line,
  List<PanelTag> tags, {
  bool failed = false,
  int most = 1,
}) {
  final parts = [
    if (line != null)
      QuietPart(line, tone: failed ? QuietTone.bad : QuietTone.quiet),
    for (final PanelTag(:text, :tone) in tags)
      if (tone != PanelTagTone.now)
        QuietPart(
          text,
          tone: switch (tone) {
            PanelTagTone.strong => QuietTone.strong,
            PanelTagTone.bad => QuietTone.bad,
            _ => QuietTone.quiet,
          },
        ),
  ];
  return parts.isEmpty ? null : QuietLine(parts, most: most);
}

/// A word or two about a row, in its quiet line.
@immutable
final class PanelTag {
  const PanelTag(
    this.text, {
    this.tone = PanelTagTone.quiet,
    this.isOnPicture = false,
  });

  final String text;
  final PanelTagTone tone;

  /// Whether the row's picture shows it: "Watched", by a full bar. The line says it
  /// only where there are no pictures, and a screen reader always.
  final bool isOnPicture;

  @override
  bool operator ==(Object other) =>
      other is PanelTag &&
      other.text == text &&
      other.tone == tone &&
      other.isOnPicture == isOnPicture;

  @override
  int get hashCode => Object.hash(text, tone, isOnPicture);

  @override
  String toString() => 'PanelTag($text, ${tone.name})';
}

enum PanelTagTone {
  /// A fact, written as it is: "6.4 GB".
  quiet,

  /// A fact that people choose by: "1080p".
  strong,

  /// What is on now, which the tick at the row's end says to the eye.
  now,

  /// What went wrong.
  bad,
}
