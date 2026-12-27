// Debrid's row on Accounts (plan 6G, R14 to R16): what it says of each standing,
// and when it has the store asked. The form it opens is debrid_form_test's.
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/extensions/debrid_answer.dart'
    show DebridProvider;
import 'package:skystream/common/extensions/debrid_settings.dart';
import 'package:skystream/common/l10n/names_in_a_row.dart';
import 'package:skystream/features/extensions/presentation/debrid_row.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../support/settings_tree_check.dart' show ContainerSettingsScope;

const _rd = DebridProvider.realDebrid;
const _ad = DebridProvider.allDebrid;
const _tb = DebridProvider.torBox;

/// A device where debrid stands as [begins], and [says] once its store is asked.
final class _Device {
  _Device(this.begins, {this.says});

  final DebridStanding begins;
  final DebridStanding? says;

  /// How often the store was asked.
  int asked = 0;

  late final ProviderContainer app = ProviderContainer.test(
    overrides: [
      debridStandingProvider.overrideWith(() => _Standing(begins)),
      debridSettingsProvider.overrideWith(() => _Store(this)),
    ],
  );

  /// What the row says, in the language [code].
  String? line([String code = 'en']) => debridRow.line(
    lookupAppLocalizations(Locale(code)),
    ContainerSettingsScope(app),
  );
}

final class _Standing extends DebridStandingNotifier {
  _Standing(this._begins);

  final DebridStanding _begins;

  @override
  DebridStanding build() => _begins;

  void say(DebridStanding standing) => state = standing;
}

final class _Store extends DebridSettings {
  _Store(this._device);

  final _Device _device;

  @override
  Future<DebridConfig> build() async {
    _device.asked++;
    final standing = ref.read(debridStandingProvider.notifier) as _Standing;
    await null;
    if (_device.says case final says?) standing.say(says);
    return const DebridConfig();
  }
}

void main() {
  for (final (name, standing, says) in [
    ('nothing while nobody knows', const DebridNotKnown(), null),
    ('off', const DebridOff(), 'Not set up'),
    ('on, by the mark', const DebridOn(), 'API key saved'),
    (
      'on, by the mark, for a free account',
      const DebridOn(premium: false),
      'Not a premium account',
    ),
    ('on', const DebridConnected(_rd), 'Real-Debrid'),
    ('on, without a name', const DebridConnected(_tb, name: ''), 'TorBox'),
    (
      'on, with a name',
      const DebridConnected(_rd, name: 'ann', premium: true),
      'Real-Debrid · ann',
    ),
    (
      'on, with a name, for a free account',
      const DebridConnected(_ad, name: 'ann', premium: false),
      'AllDebrid · ann · Not a premium account',
    ),
    (
      'refused',
      const DebridRefused(_ad),
      "AllDebrid doesn't accept the code any more",
    ),
    (
      'unread',
      const DebridUnreadable(wasSetUp: true),
      "The saved code can't be read right now",
    ),
    (
      'unread, where nobody knows of a code',
      const DebridUnreadable(wasSetUp: false),
      "The protected storage can't be read right now",
    ),
  ]) {
    test('says how debrid stands: $name', () {
      expect(_Device(standing).line(), says);
    });
  }

  test('a name keeps its own direction on a page that reads the other way', () {
    final device = _Device(const DebridConnected(_tb, name: 'ann@mail.test'));
    expect(device.line('ar'), 'TorBox · \u2068ann@mail.test\u2069');
  });

  test('is named after the services there are, in each language', () {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);
      expect(
        debridRow.title(l10n),
        namesInARow(l10n, [
          for (final service in DebridProvider.values)
            if (service != DebridProvider.none) service.label,
        ]),
        reason: '$locale',
      );
    }
  });

  // Asking can open the window for a key ring's password (6G-R14).
  for (final (standing, isAsked) in [
    (const DebridOff(), false),
    (const DebridNotKnown(), true),
    (const DebridOn(), true),
    (const DebridConnected(_rd), false),
    (const DebridRefused(_rd), false),
    (const DebridUnreadable(wasSetUp: true), true),
  ]) {
    test('has the store ${isAsked ? '' : 'not '}asked while it is '
        '${standing.runtimeType}, once for as long as it is there', () async {
      final device = _Device(standing);
      final seen = device.app.listen(debridLookProvider, (_, _) {});
      for (var i = 0; i < 3; i++) {
        device.line();
        await device.app.pump();
      }
      expect(device.asked, isAsked ? 1 : 0);
      seen.close();
    });
  }

  // After the update from v2 there may be a code that nobody has read yet.
  test('then says what the store said', () async {
    final device = _Device(
      const DebridNotKnown(),
      says: const DebridConnected(_rd, name: 'ann'),
    );
    expect(device.line(), isNull);
    await pumpEventQueue();
    expect(device.line(), 'Real-Debrid · ann');
  });
}
