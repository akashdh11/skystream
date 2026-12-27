/// The sections of Settings and the pages under them: which are shown, and
/// which page a place opens.
library;

import 'package:flutter/widgets.dart' show SizedBox;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show DeviceClass, NfIcons;
import 'package:sky_data/sky_data.dart' show PrefKey;
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/settings/setting_value.dart';
import 'package:skystream/common/settings/settings_place.dart';
import 'package:skystream/common/settings/settings_row.dart';
import 'package:skystream/common/settings/settings_scope.dart';
import 'package:skystream/common/settings/settings_tree.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../app/support/test_preferences.dart';
import '../../support/settings_tree_check.dart';

const _expert = PrefValue(PrefKey<bool>('expert', false));

SettingsSection _section(String id, SettingsPageSpec page) => SettingsSection(
  id: id,
  title: (_) => id,
  line: (_, _) => '',
  icon: NfIcons.settings,
  page: page,
);

SettingsPageSpec _page(String id, List<SettingsRow> rows) => SettingsPageSpec(
  id: id,
  title: (_) => id,
  groups: [SettingsGroup(id: 'default', rows: rows)],
);

SettingsPageSpec _body(String id) => SettingsPageSpec.body(
  id: id,
  title: (_) => id,
  body: (_) => const SizedBox(),
);

/// A page that draws itself, with pages of its own at `a…`; only `a1` has a name
/// yet.
SettingsPageSpec _hub(String id) => SettingsPageSpec.body(
  id: id,
  title: (_) => id,
  body: (_) => const SizedBox(),
  hasPage: (part) => part.startsWith('a'),
  pageTitle: (_, _, part) => part == 'a1' ? 'The first' : null,
);

SwitchRow _row(String id, {SettingsCondition? shownWhen}) => SwitchRow(
  id: id,
  icon: NfIcons.settings,
  title: (_) => id,
  value: _expert,
  shownWhen: shownWhen,
);

PageRow _opens(SettingsPageSpec page, {SettingsCondition? shownWhen}) =>
    PageRow(
      id: 'app.${page.id}',
      icon: NfIcons.settings,
      title: page.title,
      line: (_, _) => '',
      page: page,
      shownWhen: shownWhen,
    );

/// General and Subtitles, a group with no section yet, SkyStream with a page
/// that draws itself, and App with pages two and three deep. Subtitles is for a
/// TV, and App's logs for somebody who asked for them.
final _tree = SettingsTree([
  [
    _section('general', _page('general', [_row('general.a')])),
    _section(
      'subtitles',
      _page('subtitles', [_row('subtitles.a', shownWhen: onTv)]),
    ),
  ],
  [],
  [_section('skystream', _body('skystream'))],
  [
    _section(
      'app',
      _page('app', [
        _row('app.a'),
        _opens(
          _page('developer', [
            _row('app.b'),
            _opens(
              _body('logs'),
              shownWhen: (scope) => scope.watch(_expert.current),
            ),
          ]),
          shownWhen: offTv,
        ),
      ]),
    ),
  ],
]);

void main() {
  late ProviderContainer container;

  setUp(() async {
    final prefs = await testPreferences();
    container = ProviderContainer.test(
      overrides: [preferencesProvider.overrideWithValue(prefs)],
    )..listen(_expert.current, (_, _) {});
  });

  ContainerSettingsScope on(DeviceClass device) =>
      ContainerSettingsScope(container, device: device);

  group('the sections shown', () {
    List<String> ids(Iterable<SettingsSection> sections) => [
      for (final section in sections) section.id,
    ];

    test('are those with something to show, in the order of the tree', () {
      expect(ids(_tree.shown(on(DeviceClass.phone))), [
        'general',
        'skystream',
        'app',
      ]);
      expect(ids(_tree.shown(on(DeviceClass.tv))), [
        'general',
        'subtitles',
        'skystream',
        'app',
      ]);
    });

    test('stand in their groups, without a group that has none', () {
      final groups = _tree.shownGroups(on(DeviceClass.phone));

      // Each under its place in the tree, which its caption goes by.
      expect(
        {for (final (:group, :sections) in groups) group: ids(sections)},
        {
          0: ['general'],
          2: ['skystream'],
          3: ['app'],
        },
      );
    });
  });

  group('the page at a place', () {
    String? at(String path, DeviceClass device) =>
        _tree.page(SettingsPlace.tryParse(path)!, on(device))?.id;

    test("is the section's own, or one opened from there", () async {
      expect(at('general', DeviceClass.phone), 'general');
      expect(at('skystream', DeviceClass.phone), 'skystream');
      expect(at('app/developer', DeviceClass.phone), 'developer');

      await _expert.save(container.read, true);
      await pumpEventQueue();
      expect(at('app/developer/logs', DeviceClass.phone), 'logs');
    });

    test('is none where the tree has none', () {
      expect(at('nothing', DeviceClass.phone), isNull);
      expect(at('app/nothing', DeviceClass.phone), isNull);
      expect(at('developer', DeviceClass.phone), isNull);
      expect(at('general/developer', DeviceClass.phone), isNull);
      expect(at('skystream/0123456789abcdef', DeviceClass.phone), isNull);
    });

    test('is none while it is not shown', () {
      expect(at('subtitles', DeviceClass.phone), isNull);
      expect(at('subtitles', DeviceClass.tv), 'subtitles');
      expect(at('app/developer', DeviceClass.tv), isNull);
      expect(at('app/developer/logs', DeviceClass.phone), isNull);
    });

    test('is none under one that is not shown', () async {
      await _expert.save(container.read, true);
      await pumpEventQueue();
      expect(at('app/developer/logs', DeviceClass.phone), 'logs');
      expect(at('app/developer/logs', DeviceClass.tv), isNull);
    });
  });

  test('looking for a page asks the conditions on the way there and no other: '
      'what is asked is followed', () {
    Never asked(SettingsScope scope) => throw StateError('was asked');
    final tree = SettingsTree([
      [
        _section('player', _page('player', [_row('a.a', shownWhen: asked)])),
        _section(
          'app',
          _page('app', [
            _row('app.a'),
            _row('app.b', shownWhen: asked),
            _opens(_body('storage'), shownWhen: asked),
            _opens(_body('developer')),
          ]),
        ),
      ],
    ]);

    final place = SettingsPlace.tryParse('app/developer')!;
    expect(tree.page(place, on(DeviceClass.phone))?.id, 'developer');
    expect(tree.nearest(place, on(DeviceClass.phone)), place);
  });

  group('a page that draws itself has pages of its own', () {
    final l10n = AppLocalizationsEn();
    final hub = _hub('skystream');
    final tree = SettingsTree([
      [
        _section('skystream', hub),
        _section('app', _page('app', [_opens(_hub('logs'))])),
      ],
    ]);
    SettingsPlace at(String path) => SettingsPlace.tryParse(path)!;

    test('by their shape: it stands for them itself, and the router lets them '
        'through', () {
      final scope = on(DeviceClass.phone);
      expect(tree.find(at('skystream/a1')), same(hub));
      expect(tree.page(at('skystream/a1'), scope), same(hub));
      expect(tree.partAt(at('skystream/a1')), 'a1');
      expect(tree.nearest(at('skystream/a1'), scope), at('skystream/a1'));
      expect(tree.partAt(at('app/logs/a2')), 'a2');
      expect(tree.nearest(at('app/logs/a2'), scope), at('app/logs/a2'));
    });

    test('and no other: such an address goes to the page itself', () {
      final scope = on(DeviceClass.phone);
      expect(tree.find(at('skystream/b1')), isNull);
      expect(tree.partAt(at('skystream/b1')), isNull);
      expect(tree.nearest(at('skystream/b1'), scope), at('skystream'));
      // One of its own pages has none below it.
      expect(tree.nearest(at('skystream/a1/a2'), scope), at('skystream/a1'));
      // The page itself, and one that a row opens, are none of them.
      expect(tree.partAt(at('skystream')), isNull);
      expect(tree.partAt(at('app/logs')), isNull);
    });

    test('called what they are called now, and else as the page is', () {
      final scope = on(DeviceClass.phone);
      expect(tree.nameOf(at('skystream/a1'), l10n, scope), 'The first');
      expect(tree.nameOf(at('skystream/a2'), l10n, scope), 'skystream');
      expect(tree.nameOf(at('skystream'), l10n, scope), 'skystream');
      expect(tree.nameOf(at('skystream/b1'), l10n, scope), isNull);
    });
  });

  group('what the tree has at a place, shown or not', () {
    Never asked(SettingsScope scope) => throw StateError('was asked');
    final logs = _opens(_body('logs'), shownWhen: asked);
    final developer = _opens(_page('developer', [logs]), shownWhen: asked);
    final tree = SettingsTree([
      [
        _section('general', _page('general', [_row('a.a', shownWhen: asked)])),
        _section('app', _page('app', [_row('app.a'), developer])),
      ],
    ]);
    SettingsPlace place(String path) => SettingsPlace.tryParse(path)!;

    test('is a page, found without asking a condition', () {
      expect(tree.find(place('general'))?.id, 'general');
      expect(tree.find(place('app/developer')), same(developer.page));
      expect(tree.find(place('app/developer/logs')), same(logs.page));

      expect(tree.find(place('nothing')), isNull);
      expect(tree.find(place('app/nothing')), isNull);
      expect(tree.find(place('general/developer')), isNull);
      expect(tree.find(place('app/logs')), isNull);
    });

    test('and the row that opens it, but for the page of a section', () {
      expect(tree.rowTo(place('app/developer')), same(developer));
      expect(tree.rowTo(place('app/developer/logs')), same(logs));

      expect(tree.rowTo(place('app')), isNull);
      expect(tree.rowTo(place('app/nothing')), isNull);
      expect(tree.rowTo(place('nothing/developer')), isNull);
    });
  });

  group('the nearest place', () {
    String? nearest(String path, DeviceClass device) =>
        _tree.nearest(SettingsPlace.tryParse(path)!, on(device))?.toString();

    test('is the place itself when it opens', () {
      expect(nearest('general', DeviceClass.phone), 'general');
      expect(nearest('app/developer', DeviceClass.phone), 'app/developer');
    });

    test('is the page above one that is not there', () {
      expect(nearest('app/nothing', DeviceClass.phone), 'app');
      expect(nearest('app/nothing/logs', DeviceClass.phone), 'app');
      expect(nearest('skystream/x/y', DeviceClass.phone), 'skystream');
    });

    test('is the page above one that is not shown now', () async {
      expect(nearest('app/developer/logs', DeviceClass.phone), 'app/developer');
      expect(nearest('app/developer/logs', DeviceClass.tv), 'app');

      await _expert.save(container.read, true);
      await pumpEventQueue();
      expect(
        nearest('app/developer/logs', DeviceClass.phone),
        'app/developer/logs',
      );
    });

    test('is none, the list, when there is no such section', () {
      expect(nearest('nothing', DeviceClass.phone), isNull);
      expect(nearest('nothing/developer', DeviceClass.phone), isNull);
      expect(nearest('subtitles', DeviceClass.phone), isNull);
    });
  });
}
