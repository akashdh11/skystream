import 'dart:async' show FutureOr;
import 'dart:convert' show jsonDecode;
import 'dart:io' show File;

import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart' show pumpEventQueue;
import 'package:nightfall/nightfall.dart' show DeviceClass;
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Every kind of device the app runs on, with each system it can have.
///
/// These are all the pairs there are, by what the app reads of a device
/// (`readDeviceProfile`) and makes of it (`FormFactor`): Android and iOS are a
/// phone, a tablet or a TV, an Apple TV included, and a desktop system is a
/// desktop whatever its window's size.
const List<(DeviceClass, TargetPlatform)> settingsDevices = [
  (DeviceClass.phone, TargetPlatform.android),
  (DeviceClass.phone, TargetPlatform.iOS),
  (DeviceClass.tablet, TargetPlatform.android),
  (DeviceClass.tablet, TargetPlatform.iOS),
  (DeviceClass.desktop, TargetPlatform.macOS),
  (DeviceClass.desktop, TargetPlatform.windows),
  (DeviceClass.desktop, TargetPlatform.linux),
  (DeviceClass.tv, TargetPlatform.android),
  (DeviceClass.tv, TargetPlatform.iOS),
];

/// A [SettingsScope] over a container, for a test without a screen.
final class ContainerSettingsScope implements SettingsScope {
  /// What a row is told on [device] with [platform], its values read from
  /// [container].
  const ContainerSettingsScope(
    this.container, {
    this.device = DeviceClass.phone,
    this.platform = TargetPlatform.android,
  });

  /// Where [watch] reads. It follows nothing: a test asks the row again.
  final ProviderContainer container;

  @override
  final DeviceClass device;

  @override
  final TargetPlatform platform;

  @override
  T watch<T>(ProviderListenable<T> provider) => container.read(provider);
}

/// What is wrong with [tree]: one line for each fault, which names the row and
/// says what it is, and where it was seen first. None when all is well.
///
/// It looks at what a person can get to see: on each of [settingsDevices], the
/// tree over what the device's container holds, then with every value of every
/// row that is shown, picked through the row itself, and from there with the
/// values of the rows that a pick brings up. So a condition over a setting is
/// met on both its sides. One over anything else, such as what the player can
/// do, is met on the side that the container has: call it once for each, with an
/// override.
///
/// [containerOf] makes the container of a device, so a phone and a TV can have
/// different ones. The check disposes it when it is through with the device.
///
/// The faults (contract 1, rule 7):
///
/// * an id that two rows have, or two groups of a page, or a place with two
///   pages;
/// * a place that no address can lead to, because of a capital in an id, say,
///   and a row's id that is not `<section>.<row>` in lower case with hyphens;
/// * two rows of one page whose ids end alike: a page's focus stops are named by
///   that part, and `back` is the page's own;
/// * two rows that are shown together and write one name, unless both of their
///   settings say so (`SettingValue.shared`);
/// * two options of a row that save one value or stand for one, and a default
///   that is none of the options that are offered;
/// * a range whose default is no step of it;
/// * a title that is none of the app's texts, a name such as OpenSubtitles
///   included. An option's label may be one, as the languages' own names are;
/// * a text that is missing in English, Hindi or Kannada. The app shows the
///   English one then, without a sign, so what counts is which texts a row asks
///   for. [texts] has the names of those there are, by language, and is read
///   from the app's own files unless it is given;
/// * a condition, a text or a pick that throws, and a pick that is not read
///   back.
///
/// **What it doesn't see:** a row that is shown only once two settings, both of
/// them on show from the start, have both been changed. It changes one at a
/// time, and never tries every pair.
///
/// It waits for what it picked, so it can't run on the fake clock of
/// `testWidgets`.
Future<List<String>> settingsTreeFaults(
  SettingsTree tree,
  FutureOr<ProviderContainer> Function(
    DeviceClass device,
    TargetPlatform platform,
  )
  containerOf, {
  Map<String, Set<String>>? texts,
}) async {
  final check = _TreeCheck(tree, texts ?? _textsOfTheApp())..readOnce();
  for (final (device, platform) in settingsDevices) {
    final container = await containerOf(device, platform);
    await check.tryValues(
      ContainerSettingsScope(container, device: device, platform: platform),
    );
    container.dispose();
  }
  return [
    for (final MapEntry(key: fault, value: where) in check.faults.entries)
      where == null ? fault : '$fault ($where)',
  ];
}

/// The names of the app's texts in the languages every new text comes in.
Map<String, Set<String>> _textsOfTheApp() => {
  for (final language in const ['en', 'hi', 'kn'])
    language: {
      for (final name in (jsonDecode(
        File('lib/l10n/app_$language.arb').readAsStringSync(),
      ) as Map<String, Object?>).keys)
        if (!name.startsWith('@')) name,
    },
};

class _TreeCheck {
  _TreeCheck(this.tree, this.texts);

  final SettingsTree tree;
  final Map<String, Set<String>> texts;

  /// Each fault once, with where it was seen first when that matters.
  final Map<String, String?> faults = {};

  /// How a row's id is written. Its second part becomes a part of the id of the
  /// row's focus stop, which is held to the same letters.
  static final RegExp _rowId = RegExp(
    r'^[a-z0-9]+(?:-[a-z0-9]+)*\.[a-z0-9]+(?:-[a-z0-9]+)*$',
  );

  /// What was picked on the way to the state that is looked at.
  final List<String> _picks = [];

  void _fault(String fault, [ContainerSettingsScope? scope]) =>
      faults.putIfAbsent(
        fault,
        () => scope == null
            ? null
            : [scope.device.name, scope.platform.name, ..._picks].join(', '),
      );

  /// Reads what is the same on every device and whatever is picked: the ids, the
  /// titles and the options' labels.
  void readOnce() {
    final places = <String>{};
    final rows = <String>{};
    void read(SettingsPageSpec page, String place) {
      if (!places.add(place)) _fault('$place: two pages have this place');
      if (SettingsPlace.tryParse(place) == null) {
        _fault('$place: no address leads to this place');
      }
      _readTitle('page $place', page.title);
      final groups = <String>{};
      final stops = {'back': "the page's Back"};
      for (final group in page.groups) {
        if (!groups.add(group.id)) {
          _fault('$place: two groups are called ${group.id}');
        }
        if (group.note case final note?) {
          _read('page $place, group ${group.id}', 'its note', note);
        }
        if (group.title case final title?) {
          _readTitle('page $place, group ${group.id}', title);
        }
        for (final row in group.rows) {
          if (!rows.add(row.id)) _fault('${row.id}: two rows have this id');
          if (!_rowId.hasMatch(row.id)) {
            _fault('${row.id}: a row\'s id is <section>.<row>, in lower case');
          }
          final stop = row.id.substring(row.id.lastIndexOf('.') + 1);
          final other = stops.putIfAbsent(stop, () => row.id);
          if (other != row.id) {
            _fault('$place: $other and ${row.id} have one focus stop');
          }
          _readTitle(row.id, row.title);
          if (row is ChoiceRow<Object?>) _readOptions(row);
          if (row is RangeRow) _readScale(row);
          if (row is PageRow) read(row.page, '$place/${row.page.id}');
        }
      }
    }

    for (final section in tree.groups.expand((group) => group)) {
      _readTitle('section ${section.id}', section.title);
      read(section.page, section.id);
    }
  }

  /// Reads the title of [who], which has to be one of the app's texts: one that
  /// is written out is the same in every language.
  void _readTitle(String who, SettingsText title) {
    final asked = _read(who, 'its title', title);
    if (asked != null && asked.isEmpty) {
      _fault("$who: its title is none of the app's texts");
    }
  }

  void _readOptions(ChoiceRow<Object?> row) {
    final values = <Object?>{};
    final twice = <Object?>{
      for (final option in row.options)
        if (!values.add(option.value)) option.value,
    };
    for (final value in twice) {
      _fault('${row.id}: two options save $value');
    }
    for (final (place, option) in row.options.indexed) {
      if (!twice.contains(option.value) && row.debugCovering(place) > 1) {
        _fault('${row.id}: two options stand for ${option.value}');
      }
      _read(row.id, "option ${option.value}'s label", option.label);
    }
    if (row.note case final note?) _read(row.id, 'its note', note);
    _readOther(row);
  }

  /// Reads what a range says for each of its steps, and holds its default
  /// against them.
  void _readScale(RangeRow row) {
    for (var at = row.min; at <= row.max; at += row.step) {
      _read(row.id, 'its text for $at', (l10n) => row.describe(l10n, at));
    }
    if (row.help case final help?) _read(row.id, 'its help', help);
    final initial = row.value.initial;
    if (initial < row.min ||
        initial > row.max ||
        (initial - row.min) % row.step != 0) {
      _fault(
        '${row.id}: its default, $initial, is no step from ${row.min} to '
        '${row.max} by ${row.step}',
      );
    }
  }

  /// Reads the text of a stored value that is no option. Which value that would
  /// be can't be known here, so it is asked for those of the options, and one of
  /// them is enough: a text made for numbers may well throw for "none".
  void _readOther(ChoiceRow<Object?> row) {
    Object? error;
    var read = false;
    for (var place = 0; place < row.options.length; place++) {
      final l10n = _AskedTexts();
      try {
        if (row.debugOther(l10n, place) == null) return;
        read = true;
        _compareTexts(row.id, l10n.asked);
      } on Object catch (thrown) {
        error ??= thrown;
      }
    }
    if (!read && error != null) {
      _fault('${row.id}: its text for a value that is no option throws $error');
    }
  }

  /// Looks at the tree as it stands, and then with each value of each row that
  /// is shown and that [known] doesn't have. Those it has are being tried
  /// further up: what is left are the rows that the last pick brought up.
  Future<void> tryValues(
    ContainerSettingsScope scope, [
    Set<String> known = const {},
  ]) async {
    final shown = _look(scope);
    final ids = {...known, for (final row in shown) row.id};
    for (final row in shown) {
      final setting = _settingOf(row);
      if (setting == null || known.contains(row.id)) continue;
      // Two rows that share a name can change each other, as "Off" does the
      // opacity of a colour: all of them go back to what they were.
      final before = [
        for (final other in shown)
          if (_settingOf(other) case final its?
              when other.id == row.id || its.names.any(setting.names.contains))
            (row: other, setting: its, value: scope.watch(its.current)),
      ];
      final own = scope.watch(setting.current);
      for (final value in _valuesOf(row, scope)) {
        if (value == own) continue;
        if (!await _pick(row, setting, value, scope)) continue;
        _picks.add('${row.id} at $value');
        await tryValues(scope, ids);
        _picks.removeLast();
      }
      await _pick(row, setting, own, scope);
      for (final (row: other, setting: its, :value) in before) {
        if (scope.watch(its.current) != value) {
          await _pick(other, its, value, scope);
        }
      }
    }
  }

  /// Reads what can change, in the tree as it stands, and returns the rows that
  /// are shown.
  List<SettingsRow> _look(ContainerSettingsScope scope) {
    final shown = <SettingsRow>[];
    void look(SettingsPageSpec page) {
      for (final row in page.groups.expand((group) => group.rows)) {
        if (!_holds(row.id, 'its condition', row.shownWhen, scope)) continue;
        shown.add(row);
        _read(row.id, 'its line', (l10n) => row.line(l10n, scope), scope);
        if (row is ChoiceRow<Object?>) _lookAtOptions(row, scope);
        // By its own condition: one that throws on the page is that row's.
        if (row is PageRow) look(row.page);
      }
    }

    for (final section in tree.groups.expand((group) => group)) {
      _read(
        'section ${section.id}',
        'its line',
        (l10n) => section.line(l10n, scope),
        scope,
      );
      look(section.page);
    }

    final writers = <String, SettingsRow>{};
    for (final row in shown) {
      final names = switch (row) {
        ActionRow(:final writes) => writes,
        _ => _settingOf(row)?.names ?? const <String>{},
      };
      for (final name in names) {
        final other = writers.putIfAbsent(name, () => row);
        if (other.id != row.id &&
            !(_shares(row, name) && _shares(other, name))) {
          _fault('${other.id}, ${row.id}: both write "$name"', scope);
        }
      }
    }
    return shown;
  }

  static bool _shares(SettingsRow row, String name) =>
      _settingOf(row)?.shared.contains(name) ?? false;

  void _lookAtOptions(ChoiceRow<Object?> row, ContainerSettingsScope scope) {
    final offered = _offered(row, scope);
    for (final option in offered) {
      if (option.line case final line?) {
        _read(
          row.id,
          "option ${option.value}'s line",
          (l10n) => line(l10n, scope),
          scope,
        );
      }
    }
    final initial = row.value.initial;
    if (!offered.any((option) => option.covers(initial))) {
      _fault('${row.id}: its default, $initial, is no option', scope);
    }
  }

  List<SettingsOption<Object?>> _offered(
    ChoiceRow<Object?> row,
    ContainerSettingsScope scope,
  ) => [
    for (final option in row.options)
      if (_holds(
        row.id,
        "option ${option.value}'s condition",
        option.shownWhen,
        scope,
      ))
        option,
  ];

  bool _holds(
    String who,
    String part,
    SettingsCondition? condition,
    ContainerSettingsScope scope,
  ) {
    try {
      return condition?.call(scope) ?? true;
    } on Object catch (error) {
      _fault('$who: $part throws $error', scope);
      return false;
    }
  }

  /// Asks for a text, [part] of [who], and holds what it asks the app's texts
  /// for against the languages. It returns their names, or null when the text
  /// throws.
  Set<String>? _read(
    String who,
    String part,
    String? Function(AppLocalizations l10n) text, [
    ContainerSettingsScope? scope,
  ]) {
    final l10n = _AskedTexts();
    var threw = false;
    try {
      text(l10n);
    } on Object catch (error) {
      threw = true;
      _fault('$who: $part throws $error', scope);
    }
    _compareTexts(who, l10n.asked);
    return threw ? null : l10n.asked;
  }

  /// Compares the texts that [who] has [asked] for with those of each language.
  void _compareTexts(String who, Set<String> asked) {
    for (final name in asked) {
      for (final MapEntry(key: language, value: names) in texts.entries) {
        if (names.contains(name)) continue;
        // Without the part: a choice's line is the label of one of its options,
        // and one text that is missing is one fault.
        _fault('$who asks for "$name", which $language has not');
      }
    }
  }

  /// Saves [value] as a pick of it does, and says whether that is what is read
  /// afterwards. One that never comes is given up after a hundred turns of the
  /// event loop.
  Future<bool> _pick(
    SettingsRow row,
    SettingValue<Object?> setting,
    Object? value,
    ContainerSettingsScope scope,
  ) async {
    final current = scope.container.listen(setting.current, (_, _) {});
    try {
      await setting.save(scope.container.read, value);
      for (var turn = 0; turn < 100 && current.read() != value; turn++) {
        await pumpEventQueue(times: 1);
      }
      if (current.read() == value) return true;
      _fault('${row.id}: picking $value makes it ${current.read()}', scope);
    } on Object catch (error) {
      _fault('${row.id}: picking $value throws $error', scope);
    } finally {
      current.close();
    }
    return false;
  }

  static SettingValue<Object?>? _settingOf(SettingsRow row) => switch (row) {
    SwitchRow(:final value) => value,
    SteppedRow(:final setting) => setting,
    PageRow() || ActionRow() || FactRow() => null,
  };

  /// The values a person can pick in [row] on this device.
  List<Object?> _valuesOf(SettingsRow row, ContainerSettingsScope scope) =>
      switch (row) {
        SwitchRow() => const [false, true],
        ChoiceRow<Object?>() => [
          for (final option in _offered(row, scope)) option.value,
        ],
        // What a person can reach is every step. The ends and the default show
        // whether it is kept.
        RangeRow(:final min, :final max, :final value) => [
          min,
          max,
          value.initial,
        ],
        PageRow() || ActionRow() || FactRow() => const [],
      };
}

/// The app's texts, each of which says its own name and is noted in [asked].
class _AskedTexts implements AppLocalizations {
  final Set<String> asked = {};

  @override
  String get localeName => 'en';

  @override
  String noSuchMethod(Invocation invocation) {
    // `Symbol("general")`.
    final name = '${invocation.memberName}'.split('"')[1];
    asked.add(name);
    return name;
  }
}
