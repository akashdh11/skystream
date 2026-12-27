// The two rules of Settings with two panes (plan 6A, Task 6A-7): which page
// stands beside the list (R4), and what Back does (§5). What the screen does
// with them is settings_panes_test.dart's.
import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show DeviceClass;
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/features/settings/presentation/settings_note.dart';
import 'package:skystream/features/settings/presentation/settings_pane_rules.dart';

import '../../support/settings_fakes.dart';

void main() {
  final container = ProviderContainer();
  tearDownAll(container.dispose);
  final scope = SettingsScope(
    device: DeviceClass.tablet,
    platform: TargetPlatform.android,
    watch: container.read,
  );
  final inner = fakePage('inner', fakeRows('app', 1));
  final deep = fakePage('deep', [fakePageRow('app', inner)]);
  final tree = SettingsTree([
    // Never here: it has no row to show.
    [
      fakeSection('gone', [
        fakePageRow('gone', inner, shownWhen: (_) => false),
      ]),
    ],
    [
      fakeSection('general', fakeRows('general', 1)),
      fakeSection('player', fakeRows('player', 1)),
    ],
    [
      fakeSection('app', [fakePageRow('app', deep)]),
    ],
  ]);

  for (final (:name, :rest, :place, :last, :shown) in const [
    (
      name: 'the first section, when nothing says more',
      rest: null,
      place: null,
      last: null,
      shown: 'general',
    ),
    (
      name: 'the section shown last, at a bare location',
      rest: null,
      place: null,
      last: 'player',
      shown: 'player',
    ),
    (
      name: "the location's section",
      rest: null,
      place: 'player',
      last: 'app',
      shown: 'player',
    ),
    (
      name: 'the page open in it',
      rest: null,
      place: 'app/deep',
      last: 'player',
      shown: 'app/deep',
    ),
    (
      name: 'the section the keys rest on, before the location',
      rest: 'player',
      place: 'app/deep',
      last: 'app',
      shown: 'player',
    ),
    (
      name: 'the open page again, when they rest on its own section',
      rest: 'app',
      place: 'app/deep',
      last: 'player',
      shown: 'app/deep',
    ),
    (
      name: 'the section the keys rest on, at a bare location',
      rest: 'app',
      place: null,
      last: 'player',
      shown: 'app',
    ),
    (
      name: 'the nearest page above one that is not there',
      rest: null,
      place: 'app/deep/none',
      last: null,
      shown: 'app/deep',
    ),
    (
      name: "the location, when what the keys rested on has gone",
      rest: 'gone',
      place: 'player',
      last: 'app',
      shown: 'player',
    ),
    (
      name: 'the section shown last, when the location leads nowhere',
      rest: null,
      place: 'gone',
      last: 'app',
      shown: 'app',
    ),
    (
      name: 'the first section, when the last one has gone too',
      rest: 'gone',
      place: 'none',
      last: 'gone',
      shown: 'general',
    ),
  ]) {
    test('the pane shows $name', () {
      expect(
        '${settingsShownPlace(tree, scope, rest: rest, place: place == null ? null : SettingsPlace.tryParse(place), last: last)}',
        shown,
      );
    });
  }

  test('the pane shows nothing when nothing is left', () {
    expect(settingsShownPlace(const SettingsTree([[]]), scope), isNull);
  });

  group('Back', () {
    for (final (:focus, :opened, :section) in const [
      (
        focus: SettingsFocus.none,
        opened: SettingsBack.closesPage,
        section: null,
      ),
      (
        focus: SettingsFocus.page,
        opened: SettingsBack.closesPage,
        section: SettingsBack.toSection,
      ),
      (focus: SettingsFocus.list, opened: null, section: null),
      (focus: SettingsFocus.chrome, opened: null, section: null),
    ]) {
      test('with the focus at ${focus.name}: ${opened?.name} with a page '
          "open, ${section?.name} on a section's own", () {
        expect(SettingsBack.of(opened: true, focus: focus), opened);
        expect(SettingsBack.of(opened: false, focus: focus), section);
      });
    }
  });

  test('a note is for one page and is read once', () {
    final player = SettingsPlace.tryParse('player');
    final note = SettingsNote();
    addTearDown(note.dispose);
    var told = 0;
    note.addListener(() => told++);

    expect(note.takeFor(player), isFalse);
    note.leave(player);
    expect(note.isFor(null), isFalse);
    expect(note.isFor(player), isTrue);
    expect(note.takeFor(player), isTrue);
    expect(note.isFor(player), isFalse);
    expect(note.takeFor(player), isFalse);

    // Settings went elsewhere meanwhile: it is not kept for later.
    note.leave(player);
    expect(note.takeFor(SettingsPlace.tryParse('app')), isFalse);
    expect(note.takeFor(player), isFalse);

    // The list has no page to go into.
    note.leave(null);
    expect(note.takeFor(null), isFalse);
    expect(told, 2);
  });

  test('a note for a row is read once, by the page it is on', () {
    final player = SettingsPlace.tryParse('player')!;
    final note = SettingsNote();
    addTearDown(note.dispose);

    note.leave(player, row: 'player.volume');
    expect(note.takeFor(player), isTrue);
    expect(note.takeRow(SettingsPlace.tryParse('app')!), isNull);
    expect(note.takeRow(player), 'player.volume');
    // Whoever comes back later finds the page as they left it.
    expect(note.takeRow(player), isNull);

    note
      ..leave(player, row: 'player.volume')
      ..leave(player);
    expect(note.takeRow(player), isNull);
  });
}
