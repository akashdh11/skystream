import 'package:flutter/foundation.dart' show immutable, visibleForTesting;
import 'package:flutter/widgets.dart'
    show BuildContext, Color, IconData, Widget;
import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;
import 'package:skystream/common/settings/setting_value.dart';
import 'package:skystream/common/settings/settings_page_head.dart';
import 'package:skystream/common/settings/settings_scope.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// A text in the language the app speaks.
typedef SettingsText = String Function(AppLocalizations l10n);

/// A second line. It may say how something stands, and stays true: when what it
/// watches changes, it is asked again.
typedef SettingsLine = String Function(
  AppLocalizations l10n,
  SettingsScope scope,
);

/// One row of a settings page, as data (contract 1).
///
/// A row is a top-level `final` beside the code that reads its setting, and
/// `lib/app/settings/app_settings.dart` puts it in its group. It says what there
/// is to set. How that looks on a device is the settings feature's business.
///
/// A page holds rows of many types, and a layout knows a [ChoiceRow] only as a
/// `ChoiceRow<Object?>`. Dart throws when a function that takes the value is
/// read from a row known that way, so whatever takes one is a method.
sealed class SettingsRow {
  /// A row that is shown while [shownWhen] holds, or always without one.
  SettingsRow({
    required this.id,
    required this.icon,
    required this.title,
    this.shownWhen,
    this.searchText,
  }) {
    debugSettingsRowsMade++;
  }

  /// `<section>.<row>`, such as `player.seek-duration`, in lower case with
  /// hyphens. It never changes: focus, tests and search use it.
  final String id;

  /// The glyph on the row's tile.
  final IconData icon;

  /// What it is called.
  final SettingsText title;

  /// When it is shown; null is always. [isShown] is the answer to ask for.
  final SettingsCondition? shownWhen;

  /// What a search over Settings finds it by besides its title, for one whose
  /// [line] says how something stands: such a line isn't searched
  /// (`SettingsSearch`).
  final SettingsText? searchText;

  /// What stands under the title, or null when nothing does.
  String? line(AppLocalizations l10n, SettingsScope scope);

  /// Whether the row is shown now, on this device.
  bool isShown(SettingsScope scope) => shownWhen?.call(scope) ?? true;
}

/// How many rows were made, for the test that none is before Settings opens.
@visibleForTesting
int debugSettingsRowsMade = 0;

/// A setting that is on or off.
final class SwitchRow extends SettingsRow {
  /// Says "Enabled" or "Disabled", unless it has a [line] of its own.
  SwitchRow({
    required super.id,
    required super.icon,
    required super.title,
    super.shownWhen,
    super.searchText,
    required this.value,
    this.onChanged,
    SettingsLine? line,
  }) : _line = line;

  /// What the switch shows, and saves unless it has an [onChanged].
  final SettingValue<bool> value;

  /// What a press does in place of saving [value], for a switch that starts or
  /// ends something, and may ask before it does. The switch shows what [value]
  /// says, so it stays where it was when nothing comes of it. The returned
  /// future is over when that is done: until then another press does nothing.
  final Future<void> Function(BuildContext context, WidgetRef ref, bool isOn)?
  onChanged;

  final SettingsLine? _line;

  @override
  String line(AppLocalizations l10n, SettingsScope scope) =>
      _line?.call(l10n, scope) ??
      (scope.watch(value.shown) ? l10n.enabled : l10n.disabled);
}

/// How a TV sets a [ChoiceRow]'s value (plan 6B, Ruling 6B-R5).
enum OnTv {
  /// OK opens the options.
  panel,

  /// ← and → change it where it stands, too, and stop at the first option and
  /// at the last: for options that lie on a scale.
  steps,

  /// ← and → change it where it stands, too, and go round the ends: for options
  /// without an order, such as colours.
  loop,
}

/// A row that a TV can show as a stepper: ← and → set its value where it
/// stands, and OK opens its panel.
sealed class SteppedRow extends SettingsRow {
  SteppedRow({
    required super.id,
    required super.icon,
    required super.title,
    super.shownWhen,
    required String? Function(AppLocalizations l10n, SettingsScope scope)? line,
  }) : _line = line;

  final String? Function(AppLocalizations l10n, SettingsScope scope)? _line;

  /// Its value, for the one who saves it.
  SettingValue<Object?> get setting;

  /// What a button that takes the value back saves the first value of, and what
  /// tells whether there is anything to take back: the row's [setting], but for one
  /// whose value goes by others while nobody has picked it.
  SettingValue<Object?> get picked => setting;

  /// The line that the row brings itself, or null: it has none, or none now. A
  /// stepper shows its value at its end, so it has no line that only says the
  /// value.
  String? ownLine(AppLocalizations l10n, SettingsScope scope) =>
      _line?.call(l10n, scope);

  /// The texts the value can have, for the room that a stepper keeps for it.
  /// Of those that differ in their figures alone, one is enough: a stepper's
  /// figures are all as wide.
  List<String> stepTexts(AppLocalizations l10n, SettingsScope scope);

  /// The value as it is shown now, and where a step leads from there.
  SettingsSteps steps(AppLocalizations l10n, SettingsScope scope);
}

/// Where a stepper stands, and where each arrow leads.
@immutable
final class SettingsSteps {
  const SettingsSteps._({
    required this.label,
    this.swatch,
    required this.more,
    required this.less,
    SettingsStep? farMore,
    SettingsStep? farLess,
  }) : _farMore = farMore ?? more,
       _farLess = farLess ?? less;

  /// The value in words.
  final String label;

  /// The colour that it is, or null.
  final Color? swatch;

  /// One step on, or null at the end.
  final SettingsStep? more;

  /// One step back, or null at the start.
  final SettingsStep? less;

  final SettingsStep? _farMore;
  final SettingsStep? _farLess;

  /// Where an arrow leads: on for a [direction] of 1, back for -1, further when
  /// it is [held]. Null when there is nothing that way.
  SettingsStep? towards(int direction, {required bool held}) =>
      direction > 0 ? (held ? _farMore : more) : (held ? _farLess : less);
}

/// A value that a step leads to.
@immutable
final class SettingsStep {
  const SettingsStep._(this.value, this.label);

  /// What it saves.
  final Object? value;

  /// The value in words.
  final String label;
}

/// A setting with one value out of several.
final class ChoiceRow<T> extends SteppedRow {
  /// A choice among [options].
  ///
  /// `other` is the text of a stored value that is none of them, such as a
  /// buffer length that only an older version offered. Without one the value is
  /// shown as it is. `otherSwatch` is its colour, where the options have one.
  ///
  /// The row's line is the label of its option, unless it has a `line` of its
  /// own.
  ChoiceRow({
    required super.id,
    required super.icon,
    required super.title,
    super.shownWhen,
    required this.value,
    required this.options,
    super.line,
    String Function(AppLocalizations l10n, T value)? other,
    Color? Function(T value)? otherSwatch,
    this.onTv = OnTv.panel,
    this.note,
    this.changesWholeApp = false,
    SettingValue<Object?>? picked,
  }) : assert(
         onTv == OnTv.panel || !changesWholeApp,
         'a step would change the whole app at each press',
       ),
       assert(
         onTv == OnTv.panel || options.every((option) => option.ask == null),
         'a step has no moment to ask in',
       ),
       _other = other,
       _otherSwatch = otherSwatch,
       _picked = picked;

  /// What the row shows and saves.
  final SettingValue<T> value;

  /// Every option, those not shown on this device included. [choices] has the
  /// ones to pick from.
  final List<SettingsOption<T>> options;

  /// How a TV sets it. Elsewhere a press always opens the options.
  final OnTv onTv;

  /// A sentence about all of the options, under them, or null for none.
  final SettingsText? note;

  /// Whether a pick changes the whole app, as another language does. It is saved
  /// once the picker has left the screen, because it would otherwise redraw
  /// everything while the picker still closes, and turn a panel to the other
  /// side when the new language reads the other way.
  final bool changesWholeApp;

  final String Function(AppLocalizations l10n, T value)? _other;
  final Color? Function(T value)? _otherSwatch;
  final SettingValue<Object?>? _picked;

  @override
  SettingValue<T> get setting => value;

  @override
  SettingValue<Object?> get picked => _picked ?? value;

  /// The row's own line, else the text of the value as it is shown: its option's
  /// label, also when that option is not offered here, and else its own.
  @override
  String line(AppLocalizations l10n, SettingsScope scope) =>
      ownLine(l10n, scope) ?? _labelOf(l10n, scope.watch(value.shown));

  /// The colour that the value is, or null: what the row draws at its end.
  Color? swatchOf(SettingsScope scope) => _swatchOf(scope.watch(value.shown));

  Color? _swatchOf(T present) {
    final option = _optionOf(present);
    return option == null ? _otherSwatch?.call(present) : option.swatch;
  }

  SettingsOption<T>? _optionOf(T present) {
    for (final option in options) {
      if (option.covers(present)) return option;
    }
    return null;
  }

  String _labelOf(AppLocalizations l10n, T present) =>
      _optionOf(present)?.label(l10n) ??
      _other?.call(l10n, present) ??
      '$present';

  List<SettingsOption<T>> _offered(SettingsScope scope) => [
    for (final option in options)
      if (option.isShown(scope)) option,
  ];

  /// What there is to pick from now.
  SettingsChoices choices(AppLocalizations l10n, SettingsScope scope) {
    final offered = _offered(scope);
    final present = scope.watch(value.shown);
    int? placeOf(T value) {
      final place = offered.indexWhere((option) => option.covers(value));
      return place < 0 ? null : place;
    }

    return SettingsChoices._(
      options: [
        for (final option in offered)
          SettingsChoice._(
            option.label(l10n),
            line: option.line?.call(l10n, scope),
            swatch: option.swatch,
            value: option.value,
            ask: option.ask,
          ),
      ],
      chosen: placeOf(present),
      initial: placeOf(value.initial),
    );
  }

  @override
  List<String> stepTexts(AppLocalizations l10n, SettingsScope scope) => [
    for (final option in _offered(scope)) option.label(l10n),
  ];

  /// From an option to its neighbours. A value that is no option goes to the
  /// first one both ways, and a number to the nearest one that way.
  @override
  SettingsSteps steps(AppLocalizations l10n, SettingsScope scope) {
    final offered = _offered(scope);
    final present = scope.watch(value.shown);
    final at = offered.indexWhere((option) => option.covers(present));
    SettingsStep? to(int place) {
      final count = offered.length;
      final there = onTv == OnTv.loop && at >= 0 && count > 1
          ? place % count
          : place;
      if (there < 0 || there >= count || there == at) return null;
      final option = offered[there];
      return SettingsStep._(option.value, option.label(l10n));
    }

    final (more, less) = switch (present) {
      _ when at >= 0 => (at + 1, at - 1),
      // A colour is a number too, and has no order.
      _ when _swatchOf(present) != null => (0, 0),
      final num present => _besideNumber(offered, present),
      _ => (0, 0),
    };
    return SettingsSteps._(
      label: _labelOf(l10n, present),
      swatch: _swatchOf(present),
      more: to(more),
      less: to(less),
    );
  }

  /// The places of the options next to [present], a number that is none of them:
  /// the lowest above it, and the highest below it. A place outside the list is
  /// for a side that has none.
  static (int, int) _besideNumber<T>(
    List<SettingsOption<T>> offered,
    num present,
  ) {
    var above = -1;
    var below = -1;
    for (final (place, option) in offered.indexed) {
      final value = option.value;
      if (value is! num) continue;
      if (value > present &&
          (above < 0 || value < (offered[above].value as num))) {
        above = place;
      }
      if (value < present &&
          (below < 0 || value > (offered[below].value as num))) {
        below = place;
      }
    }
    return (above, below);
  }

  /// The text for a stored value that is no option, as it is for the value of
  /// the option at [place]; null without such a text.
  ///
  /// For the tree's check, which has to know what the text asks for, and can't
  /// know a stored value that is no option. It takes no value itself, because a
  /// layout knows the row without its type.
  @visibleForTesting
  String? debugOther(AppLocalizations l10n, int place) =>
      _other?.call(l10n, options[place].value);

  /// How many options stand for the value of the one at [place]: one, when all
  /// is well. For the tree's check.
  @visibleForTesting
  int debugCovering(int place) =>
      options.where((option) => option.covers(options[place].value)).length;
}

/// One option of a [ChoiceRow] as a picker shows it.
@immutable
final class SettingsChoice {
  const SettingsChoice._(
    this.label, {
    this.line,
    this.swatch,
    required this.value,
    this.ask,
  });

  /// What it is called.
  final String label;

  /// What stands under its label, or null when nothing does.
  final String? line;

  /// The colour it stands for, or null for none.
  final Color? swatch;

  /// What it saves, unless it has an [ask].
  final Object? value;

  /// Asks the person for the value to save, or null when it is [value].
  final Future<Object?> Function(BuildContext context, WidgetRef ref)? ask;
}

/// The options of a [ChoiceRow] at one moment, as a picker shows them.
///
/// It has no type of a value: an option is its place in [options]. The answer of
/// a picker that stayed open is a place in this list, so it is the option that
/// was pressed, whatever the row offers by then.
@immutable
final class SettingsChoices {
  const SettingsChoices._({
    required this.options,
    required this.chosen,
    required this.initial,
  });

  /// The options that are shown.
  final List<SettingsChoice> options;

  /// The place of the option that stands for the value, or null when none does.
  final int? chosen;

  /// The place of the option that is the default.
  final int? initial;
}

/// A whole number on a scale (plan 6B, Rulings 6B-R3 to R5): a slider in a form
/// on a phone, a tablet and a desktop, and a stepper on a TV.
final class RangeRow extends SteppedRow {
  /// A number from [min] to [max] in steps of [step], which [describe] says in
  /// words, such as "150 %".
  ///
  /// The row's line is the value in words, unless it has a `line` of its own.
  RangeRow({
    required super.id,
    required super.icon,
    required super.title,
    super.shownWhen,
    required this.value,
    required this.min,
    required this.max,
    required this.step,
    this.heldStep,
    required this.describe,
    super.line,
    this.help,
    this.preview,
  }) : assert(step > 0 && min < max, 'a range goes from its min to its max'),
       assert((max - min) % step == 0, 'a range is a number of whole steps'),
       assert(
         heldStep == null || (heldStep > 0 && heldStep % step == 0),
         'a held step is a number of whole steps',
       );

  /// What the row shows and saves.
  final SettingValue<int> value;

  /// The lowest value.
  final int min;

  /// The highest value.
  final int max;

  /// How far apart two values are that can be set.
  final int step;

  /// How far an arrow goes at each repeat while it is held on a TV, or null for
  /// a [step]. It always lands on a step of the scale.
  final int? heldStep;

  /// Says a value in words.
  final String Function(AppLocalizations l10n, int value) describe;

  /// What the setting does, in the form and in a TV's panel, or null.
  final SettingsText? help;

  /// What the value looks like, over the slider in the form, or null. It follows
  /// the value by its `shown`.
  final Widget Function(BuildContext context)? preview;

  @override
  SettingValue<int> get setting => value;

  @override
  String line(AppLocalizations l10n, SettingsScope scope) =>
      ownLine(l10n, scope) ?? describe(l10n, scope.watch(value.shown));

  @override
  List<String> stepTexts(AppLocalizations l10n, SettingsScope scope) {
    // To measure all 71 text sizes would take a weak TV longer than the row.
    final shapes = <String>{};
    return [
      for (var at = min; at <= max; at += step)
        if (describe(l10n, at) case final text
            when shapes.add(text.replaceAll(_figure, '0')))
          text,
    ];
  }

  static final RegExp _figure = RegExp('[0-9]');

  /// The next step that way from the value as it is shown, one that lies between
  /// two steps included, and no further than the end.
  @override
  SettingsSteps steps(AppLocalizations l10n, SettingsScope scope) {
    final present = scope.watch(value.shown);
    SettingsStep? to(int direction, int by) {
      final next = _from(present, direction, by);
      return next == null ? null : SettingsStep._(next, describe(l10n, next));
    }

    final far = heldStep;
    return SettingsSteps._(
      label: describe(l10n, present),
      more: to(1, step),
      less: to(-1, step),
      farMore: far == null ? null : to(1, far),
      farLess: far == null ? null : to(-1, far),
    );
  }

  /// The value that lies [by] on from [present], or back, or null when nothing
  /// lies that way. From between two steps the nearest one that way counts as a
  /// step gone.
  int? _from(int present, int direction, int by) {
    if (direction > 0 ? present >= max : present <= min) return null;
    if (direction > 0 ? present < min : present > max) {
      return direction > 0 ? min : max;
    }
    final steps = by ~/ step;
    final at = (present - min) ~/ step;
    final between = (present - min) % step != 0;
    final to = min + (at + (direction > 0 ? steps : -steps)) * step;
    // Towards less, from between two steps, the one below is a step gone.
    final landed = direction < 0 && between ? to + step : to;
    return landed < min
        ? min
        : landed > max
        ? max
        : landed;
  }
}

/// A row that opens a page, one level deeper.
final class PageRow extends SettingsRow {
  /// Opens [page].
  PageRow({
    required super.id,
    required super.icon,
    required super.title,
    super.shownWhen,
    required this.page,
    required SettingsLine line,
  }) : _line = line;

  /// The page it opens.
  final SettingsPageSpec page;

  final SettingsLine _line;

  @override
  String line(AppLocalizations l10n, SettingsScope scope) => _line(l10n, scope);

  /// A page with nothing on it is not opened, so its row is not shown either.
  @override
  bool isShown(SettingsScope scope) =>
      super.isShown(scope) && page.isShown(scope);
}

/// How an [ActionRow] looks.
enum SettingsTone {
  /// As any other row.
  normal,

  /// Red: it removes something for good.
  danger,
}

/// A row that does something: it opens a form, asks a question, leaves the app.
final class ActionRow extends SettingsRow {
  /// Calls [onPressed] when it is pressed.
  ActionRow({
    required super.id,
    required super.icon,
    required super.title,
    super.shownWhen,
    super.searchText,
    required this.onPressed,
    String? Function(AppLocalizations l10n, SettingsScope scope)? line,
    this.tone = SettingsTone.normal,
    this.external = false,
    this.opens = false,
    this.writes = const {},
  }) : assert(!(external && opens), 'it leaves the app, or it opens in it'),
       _line = line;

  /// What it does. The returned future is over when that is done.
  ///
  /// One that sets a setting does so through `settingEditsProvider`, as the
  /// other rows do (`settingSaver` of the Settings feature is the short way):
  /// written straight to the store, it could be undone by a value of that name
  /// that still waits its turn.
  final Future<void> Function(BuildContext context, WidgetRef ref) onPressed;

  /// How it looks.
  final SettingsTone tone;

  /// Whether it leaves the app, as a link to a website does.
  final bool external;

  /// Whether something opens for a press, a form or a card, before anything is
  /// done: the row has an arrow then, as one that opens a list of options has.
  final bool opens;

  /// The names it writes in the store, as a form for an address does. For the
  /// tree's check, which can't see into [onPressed]: no other row that is shown
  /// with it may write one of them. One that puts other rows' settings back to
  /// their defaults leaves them out.
  final Set<String> writes;

  /// Null for one that has nothing to say, or nothing yet.
  final String? Function(AppLocalizations l10n, SettingsScope scope)? _line;

  @override
  String? line(AppLocalizations l10n, SettingsScope scope) =>
      _line?.call(l10n, scope);
}

/// Something to read, such as the app's version. It can't be pressed.
final class FactRow extends SettingsRow {
  /// Says `value`, its [line].
  FactRow({
    required super.id,
    required super.icon,
    required super.title,
    super.shownWhen,
    required SettingsLine value,
    this.valueAtEnd = false,
  }) : _value = value;

  /// Whether the value stands at the row's end, for a few words in a list of such
  /// rows, and not under the title.
  final bool valueAtEnd;

  final SettingsLine _value;

  @override
  String line(AppLocalizations l10n, SettingsScope scope) =>
      _value(l10n, scope);
}

/// One option of a [ChoiceRow].
final class SettingsOption<T> {
  /// The option that saves [value], called [label].
  ///
  /// With an [ask] it saves what the person answers instead. `covers` says then
  /// which values are its own, so that it has the tick while one of them is in
  /// force; [value] is an example of them.
  const SettingsOption(
    this.value,
    this.label, {
    this.line,
    this.swatch,
    this.shownWhen,
    bool Function(T value)? covers,
    this.ask,
  }) : assert(
         ask == null || covers != null,
         'say which values come from asking',
       ),
       _covers = covers;

  /// What picking it saves.
  final T value;

  /// What it is called.
  final SettingsText label;

  /// What stands under its label, or null when nothing does.
  final SettingsLine? line;

  /// The colour it stands for, or null for none. Its [label] names the colour.
  final Color? swatch;

  /// When it is offered; null is always. [isShown] is the answer to ask for.
  final SettingsCondition? shownWhen;

  final bool Function(T value)? _covers;

  /// Asks the person for the value, in a form say, and answers with null when
  /// they leave it as it was. It opens once the picker has gone.
  final Future<T?> Function(BuildContext context, WidgetRef ref)? ask;

  /// Whether the option is offered now, on this device.
  bool isShown(SettingsScope scope) => shownWhen?.call(scope) ?? true;

  /// Whether the option stands for [value]: it saves it, or it covers it.
  bool covers(T value) =>
      value == this.value || (_covers?.call(value) ?? false);
}

/// Rows that belong together on a page.
final class SettingsGroup {
  /// The [rows] under one [title], or under none.
  const SettingsGroup({
    required this.id,
    required this.rows,
    this.rowsOf,
    this.title,
    this.aside,
    this.note,
  }) : assert(aside == null || title != null, 'it stands beside the title');

  /// Its name in its page, such as `gestures`; `default` for a page's first
  /// group when it has no title.
  final String id;

  /// Its rows, top to bottom.
  final List<SettingsRow> rows;

  /// Rows that stand before [rows], and whose number changes: one for each of a
  /// person's devices, say. What it watches is followed.
  ///
  /// They are there to be seen. The search doesn't find them, and the tree doesn't
  /// know them: so none of them opens a page or keeps a setting, and a page isn't
  /// shown for them alone. Each has an id of its own that stays with what it
  /// stands for.
  final List<SettingsRow> Function(SettingsScope scope)? rowsOf;

  /// The caption over it, or null when it has none.
  final SettingsText? title;

  /// A few words at the end of the caption's line, or null for none.
  final SettingsLine? aside;

  /// A sentence about all of its rows, between the caption and them, or null for
  /// none.
  final SettingsText? note;
}

/// What a page of Settings holds: groups of rows, or anything else.
final class SettingsPageSpec {
  /// A page of rows.
  const SettingsPageSpec({
    required this.id,
    required this.title,
    required this.groups,
    this.pinned,
    this.notice,
  }) : body = null,
       head = null,
       wide = false,
       beside = null,
       hasPage = null,
       pageTitle = null;

  /// A page that draws itself, such as the logs.
  ///
  /// Settings gives it a title, a way back, a focus group and, on a TV, the
  /// first focus. So it has none of its own, no `Scaffold` either, keeps clear
  /// of the bars at the sides and at the bottom, and names its own groups and
  /// its `PageStorageKey` by its place, because all sections may share one route
  /// (contract 1, "A page that draws itself").
  ///
  /// It can have pages of its own, as many as it likes, which no row of the tree
  /// opens: a hub has one for each repository. [hasPage] says which. There
  /// [body] is drawn too, and asks `SettingsBodyPlace` for the page it is at.
  const SettingsPageSpec.body({
    required this.id,
    required this.title,
    required Widget Function(BuildContext context) this.body,
    this.head,
    this.wide = false,
    this.beside,
    this.hasPage,
    this.pageTitle,
  }) : groups = const [],
       pinned = null,
       notice = null;

  /// Its part of a place: lower-case letters, digits and hyphens. A section's
  /// own page has the section's.
  final String id;

  /// What it is called.
  final SettingsText title;

  /// Its groups, top to bottom. None on a page that draws itself.
  final List<SettingsGroup> groups;

  /// What stays in sight over the rows, as a preview of what they set does, or
  /// null for nothing. It holds nothing that takes the focus.
  final Widget Function(BuildContext context)? pinned;

  /// Something that a person should know about all of the page as things are
  /// now, over its first row, or null for nothing. It says when that is, and
  /// null while it isn't. A TV has the page's name over it.
  ///
  /// A page that draws itself has a place of its own for it.
  final String? Function(AppLocalizations l10n, SettingsScope scope)? notice;

  /// What a page that draws itself draws, or null on a page of rows.
  final Widget Function(BuildContext context)? body;

  /// What a page that draws itself puts into its header, or null for its name
  /// alone. A TV has no header, and doesn't ask.
  final SettingsPageHeadBuilder? head;

  /// Whether a page that draws itself does something with more room than a page
  /// of rows, such as two halves beside each other. On a computer and a tablet it
  /// has all of the room beside the list of the sections then, up to 1,900 dp. Any
  /// other page is one column, which text can be read across. Where a computer's
  /// window has more room than that, the page stands in the middle of it. A TV has
  /// one width for every page.
  final bool wide;

  /// Whether a page of its own stands beside what else is on a page that draws
  /// itself, where that has this much `room` from side to side, in dp; null for
  /// never. Else it takes the page's place, with a Back.
  ///
  /// It is asked where Settings has two panes, not on a TV, and of a section's own
  /// page alone: Back goes from there to the list of the sections, whatever stands
  /// in it.
  final bool Function(double room)? beside;

  /// Whether a page that draws itself has one of its own at the part `id` of a
  /// place, or null when it has none.
  ///
  /// It goes **by the shape of `id` alone**: the router asks it for an address
  /// before anything is read. What nothing stands behind, the page itself finds
  /// out, and closes.
  final bool Function(String id)? hasPage;

  /// What the page of its own at `id` is called now, or null while nobody knows:
  /// it has [title] until then. It may watch what it is called by.
  final String? Function(AppLocalizations l10n, SettingsScope scope, String id)?
  pageTitle;

  /// The groups as they are shown now: each with the rows that are, and none
  /// without one.
  List<SettingsGroup> shown(SettingsScope scope) => [
    for (final group in groups)
      if ([
            ...?group.rowsOf?.call(scope),
            ...group.rows,
          ].where((row) => row.isShown(scope)).toList()
          case final rows when rows.isNotEmpty)
        SettingsGroup(
          id: group.id,
          rows: rows,
          title: group.title,
          aside: group.aside,
          note: group.note,
        ),
  ];

  /// Whether the page has anything to show now, on this device.
  bool isShown(SettingsScope scope) =>
      body != null ||
      groups.any((group) => group.rows.any((row) => row.isShown(scope)));
}
