// What Android's notification says while another player plays a torrent.
import 'dart:ui' show Locale;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/l10n/app_locale.dart';
import 'package:skystream/features/player/data/torrent_service_provider.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

class _Locale extends AppLocale {
  @override
  Locale build() => const Locale('en');

  void change(Locale locale) => state = locale;
}

void main() {
  test('the words are in the language that the app has at the moment', () {
    final container = ProviderContainer(
      overrides: [appLocaleProvider.overrideWith(_Locale.new)],
    );
    addTearDown(container.dispose);
    final torrents = container.read(torrentServiceProvider);
    addTearDown(() => torrents.externalWords = null);

    void expectWordsOf(Locale locale) {
      final l10n = lookupAppLocalizations(locale);
      expect(torrents.externalWords!(), (
        channel: l10n.playerKeepRunningChannel,
        title: l10n.playerKeepRunningTitle,
        text: l10n.playerKeepRunningText,
        stop: l10n.playerKeepRunningStop,
      ));
    }

    expectWordsOf(const Locale('en'));
    (container.read(appLocaleProvider.notifier) as _Locale).change(
      const Locale('kn'),
    );
    expectWordsOf(const Locale('kn'));
  });
}
