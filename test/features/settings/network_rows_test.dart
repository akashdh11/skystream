/// The Network rows of Settings: what they say and offer, that a choice and its
/// address are saved as one, that a person's own address is shown by its host
/// only, and the form that asks for it. How an address is tried is
/// test/common/net/doh_trial_test.dart's.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfButton, NfToastHost;
import 'package:sky_data/sky_data.dart' show LegacyPrefsSource, Preferences;
import 'package:sky_net/sky_net.dart'
    show DohFailureReason, DohProvider, DohResolver, DohSettings;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, press;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/net/doh_settings_store.dart'
    show PrefsDohSettingsStore;
import 'package:skystream/common/net/doh_trial.dart' show dohTrialProvider;
import 'package:skystream/common/net/doh_watch.dart' show dohSilentProvider;
import 'package:skystream/common/net/net_providers.dart'
    show dohResolverProvider, dohSettingsProvider, dohSettingsStoreProvider;
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/features/settings/rows/network_rows.dart'
    show DnsService;
import 'package:skystream/features/settings/settings.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../app/support/test_preferences.dart';
import '../../support/app_golden.dart';
import '../../support/settings_tree_check.dart' show ContainerSettingsScope;
import '../../support/test_logging.dart';

final _l10n = AppLocalizationsEn();

/// A service of the person's own, with their id in its address.
const _own = 'https://dns.example/u/4711';

/// How the store is left with [provider] in force.
Map<String, Object> _with(String provider, [String address = '']) => {
  'doh_enabled': true,
  'doh_provider': provider,
  'doh_custom_url': address,
};

/// v2's preferences, which can't be read.
class _UnreadableV2 implements LegacyPrefsSource {
  @override
  Future<Object?> get(String key) async => throw StateError('unreadable');
}

/// Stands in for trying an address: each question waits for [answer].
class _Trial {
  final List<({Uri service, Completer<DohFailureReason?> answer})> _asked = [];

  /// The addresses that were tried.
  List<String> get asked => [for (final one in _asked) '${one.service}'];

  /// Which of them nobody wanted to know about any more.
  final Set<int> stopped = {};

  Future<DohFailureReason?> call(Uri service, {required Future<void> stopped}) {
    final index = _asked.length;
    final answer = Completer<DohFailureReason?>();
    _asked.add((service: service, answer: answer));
    unawaited(
      stopped.then((_) {
        if (!answer.isCompleted) this.stopped.add(index);
      }),
    );
    return answer.future;
  }

  /// Answers the last question.
  void answer(DohFailureReason? reason) => _asked.last.answer.complete(reason);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // Whether three buttons fit side by side on a TV depends on their words.
  setUpAll(loadAppTestFonts);

  late Preferences prefs;
  late ContainerSettingsScope scope;

  Future<void> open(Map<String, Object> stored, {bool silent = false}) async {
    prefs = await testPreferences(stored);
    scope = ContainerSettingsScope(
      ProviderContainer.test(
        overrides: [
          preferencesProvider.overrideWithValue(prefs),
          dohSilentProvider.overrideWithValue(silent),
        ],
      ),
    );
  }

  DohSettings now() => scope.container.read(dohSettingsProvider);
  String serviceLine() => dnsServiceRow.line(_l10n, scope);

  group('The rows', () {
    test('are the switch alone while it is off, and the service with it once '
        'it is on', () async {
      await open({'doh_enabled': false});
      expect(dnsServiceRow.isShown(scope), isFalse);
      await dnsRow.value.save(scope.container.read, true);
      await pumpEventQueue();
      expect(now(), const DohSettings(enabled: true));
      expect(dnsServiceRow.isShown(scope), isTrue);
      expect(serviceLine(), 'Cloudflare');
      expect(prefs.peekRaw('doh_enabled'), true);
    });

    test("take a choice although v2's settings can't be read", () async {
      final prefs = await testPreferences();
      final container = ProviderContainer.test(
        overrides: [
          preferencesProvider.overrideWithValue(prefs),
          dohSettingsStoreProvider.overrideWithValue(
            PrefsDohSettingsStore(prefs, v2: _UnreadableV2()),
          ),
        ],
      );
      expect(container.read(dohSettingsProvider), const DohSettings());
      await pumpEventQueue();
      await dnsRow.value.save(container.read, true);
      await pumpEventQueue();
      expect(
        container.read(dohSettingsProvider),
        const DohSettings(enabled: true),
      );
      expect(prefs.peekRaw('doh_enabled'), true);
    });

    test(
      'offer each service with its host, and none that has closed',
      () async {
        await open(_with('cloudflare'));
        final choices = dnsServiceRow.choices(_l10n, scope);
        expect(
          [for (final option in choices.options) (option.label, option.line)],
          [
            ('Cloudflare', 'cloudflare-dns.com'),
            ('Google', 'dns.google'),
            ('AdGuard', 'dns.adguard-dns.com · blocks ads'),
            ('Quad9', 'dns.quad9.net'),
            ('DNS.SB', 'doh.dns.sb'),
            ('Canadian Shield', 'private.canadianshield.cira.ca'),
            ('Custom', 'Enter your own DoH URL'),
          ],
        );
        expect(choices.chosen, 0);
      },
    );

    test('name a service that is stored and offered no more', () async {
      await open(_with('dnsWatch'));
      expect(serviceLine(), 'DNS.Watch');
      expect(dnsServiceRow.choices(_l10n, scope).chosen, isNull);
    });

    test('say that the service is silent, and who answers instead', () async {
      await open(_with('quad9'), silent: true);
      expect(
        serviceLine(),
        "Quad9 · doesn't answer, so your device's DNS is used",
      );
    });

    test('show a person\'s own address by its host, and say when there is '
        'none', () async {
      await open(_with('custom', _own));
      expect(serviceLine(), 'dns.example');
      final choices = dnsServiceRow.choices(_l10n, scope);
      expect(choices.options[choices.chosen!].label, 'Custom');
      expect(choices.options.last.line, 'dns.example');
      expect(
        '${scope.watch(dnsServiceRow.value.shown)}',
        'DnsService(custom, dns.example)',
      );
      await open(_with('custom'));
      expect(serviceLine(), 'Custom (not set)');
    });

    test('save a service and its address in one change, and keep the address '
        'when another service is picked', () async {
      await open(_with('cloudflare'));
      final changes = <DohSettings>[];
      final heard = scope.container
          .read(dohSettingsStoreProvider)
          .changes
          .listen(changes.add);
      addTearDown(heard.cancel);
      Future<void> pick(DnsService service) async {
        await dnsServiceRow.value.save(scope.container.read, service);
        await pumpEventQueue();
      }

      const own = DohSettings(
        enabled: true,
        provider: DohProvider.custom,
        customUrl: _own,
      );
      await pick(const DnsService(DohProvider.custom, address: _own));
      expect(changes, [own]);
      await pick(const DnsService(DohProvider.google));
      expect(changes, [own, own.copyWith(provider: DohProvider.google)]);
      expect(now(), changes.last);
      expect(prefs.peekRaw('doh_custom_url'), _own);
    });
  });

  group('The form for an address', () {
    late _Trial trial;

    /// Opens Network's page and presses "Custom" among the services.
    Future<void> ask(
      WidgetTester tester, {
      String address = '',
      FormFactorPreset preset = FormFactorPreset.desktop,
    }) async {
      trial = _Trial();
      prefs = await testPreferences(_with('cloudflare', address));
      await pumpAppScreen(
        tester,
        NfToastHost(
          suppressed: const AlwaysStoppedAnimation<bool>(false),
          child: SettingsPlacePage(
            tree: SettingsTree([
              [
                SettingsSection(
                  id: 'network',
                  title: (_) => 'Network',
                  line: (_, _) => '',
                  icon: dnsRow.icon,
                  page: SettingsPageSpec(
                    id: 'network',
                    title: (_) => 'Network',
                    groups: [
                      SettingsGroup(
                        id: 'default',
                        rows: [dnsRow, dnsServiceRow, githubProxyRow],
                      ),
                    ],
                  ),
                ),
              ],
            ]),
            place: SettingsPlace.tryParse('network')!,
            onGo: (_) {},
          ),
        ),
        preset: preset,
        overrides: [
          preferencesProvider.overrideWithValue(prefs),
          dohSilentProvider.overrideWithValue(false),
          dohTrialProvider.overrideWithValue(trial.call),
          // The app's asks each new service whether it works, over a network
          // and after a time that a widget test doesn't have.
          dohResolverProvider.overrideWith((ref) {
            final store = ref.read(dohSettingsStoreProvider);
            final resolver = DohResolver()..apply(store.load() as DohSettings);
            final changes = store.changes.listen(resolver.apply);
            ref
              ..onDispose(changes.cancel)
              ..onDispose(resolver.close);
            return resolver;
          }),
        ],
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(_l10n.dohProvider));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Custom'));
      await tester.pumpAndSettle();
      expect(find.text('Custom DoH URL'), findsOneWidget);
    }

    Finder button(String label) => find.widgetWithText(NfButton, label);

    Future<void> save(WidgetTester tester, [String label = 'Save']) async {
      await tester.tap(button(label));
      await tester.pump();
    }

    String stored() =>
        '${prefs.peekRaw('doh_provider')} ${prefs.peekRaw('doh_custom_url')}';

    testWidgets('keeps an address that works, without the end of a template', (
      tester,
    ) async {
      await ask(tester);
      await tester.enterText(find.byType(EditableText), '$_own{?dns}');
      await save(tester);
      expect(trial.asked, [_own]);
      expect(stored(), 'cloudflare ');
      trial.answer(null);
      await tester.pumpAndSettle();
      expect(find.text('Custom DoH URL'), findsNothing);
      expect(stored(), 'custom $_own');
      expect(find.text('dns.example'), findsOneWidget);
    });

    testWidgets('asks nobody for what is no address, and says what one is', (
      tester,
    ) async {
      await ask(tester);
      for (final typed in ['', 'http://dns.example/q']) {
        await tester.enterText(find.byType(EditableText), typed);
        await save(tester);
        expect(
          find.text('Enter an address that starts with https://'),
          findsOneWidget,
        );
        expect(button('Save anyway'), findsNothing);
      }
      expect(trial.asked, isEmpty);
    });

    testWidgets('says why an address does not work, by its host, and keeps it '
        'all the same if told to', (tester) async {
      await ask(tester);
      await tester.enterText(find.byType(EditableText), _own);
      var label = 'Save';
      for (final (reason, words) in [
        (DohFailureReason.noAnswer, "dns.example doesn't answer."),
        (
          DohFailureReason.notDns,
          'dns.example answers, but not as a DNS over HTTPS server.',
        ),
        (DohFailureReason.refused, 'dns.example refuses to answer this app.'),
      ]) {
        await save(tester, label);
        expect(button('Save anyway'), findsNothing);
        trial.answer(reason);
        await tester.pumpAndSettle();
        expect(find.text(words), findsOneWidget);
        label = 'Retry';
      }
      await save(tester, 'Save anyway');
      await tester.pumpAndSettle();
      expect(stored(), 'custom $_own');
    });

    testLogging('an id in the address is in its field alone: in no other text '
        'and not in the log', (tester) async {
      await ask(tester);
      void expectHidden() {
        expect(
          find.byWidgetPredicate(
            (widget) =>
                (widget is Text &&
                    '${widget.data}${widget.textSpan?.toPlainText()}'.contains(
                      '4711',
                    )) ||
                (widget is Semantics &&
                    '${widget.properties.label}${widget.properties.value}'
                        .contains('4711')),
          ),
          findsNothing,
        );
        expectLogHoldsNone(['4711']);
      }

      await tester.enterText(find.byType(EditableText), _own);
      await save(tester);
      expectHidden();
      trial.answer(DohFailureReason.refused);
      await tester.pumpAndSettle();
      expectHidden();
      await save(tester, 'Save anyway');
      await tester.pumpAndSettle();
      expect(stored(), 'custom $_own');
      expectHidden();
      await tester.tap(find.text(_l10n.dohProvider));
      await tester.pumpAndSettle();
      expect(find.text('Custom'), findsOneWidget);
      expectHidden();
    });

    testWidgets('keeps nothing that was not tried: another text takes the '
        'reason and "Save anyway" away', (tester) async {
      await ask(tester);
      await tester.enterText(find.byType(EditableText), _own);
      await save(tester);
      trial.answer(DohFailureReason.noAnswer);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), 'https://b.example');
      await tester.pumpAndSettle();
      expect(find.text("dns.example doesn't answer."), findsNothing);
      expect(button('Save anyway'), findsNothing);
      expect(button('Save'), findsOneWidget);
    });

    testWidgets('a text that changes while it is tried stops the question, and '
        'its answer is not that of the new text', (tester) async {
      await ask(tester);
      await tester.enterText(find.byType(EditableText), _own);
      await save(tester);
      await tester.enterText(find.byType(EditableText), 'https://b.example');
      await tester.pump();
      expect(trial.stopped, {0});
      trial.answer(null);
      await tester.pumpAndSettle();
      expect(find.text('Custom DoH URL'), findsOneWidget);
      expect(stored(), 'cloudflare ');
      await save(tester);
      expect(trial.asked, [_own, 'https://b.example']);
      trial.answer(null);
      await tester.pumpAndSettle();
      expect(stored(), 'custom https://b.example');
    });

    testWidgets('Back while it is tried stops the question and leaves '
        'everything as it was', (tester) async {
      await ask(tester);
      await tester.enterText(find.byType(EditableText), _own);
      await save(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Custom DoH URL'), findsNothing);
      expect(trial.stopped, {0});
      trial.answer(null);
      await tester.pumpAndSettle();
      expect(stored(), 'cloudflare ');
      expect(find.text('Cloudflare'), findsOneWidget);
    });

    testWidgets('begins with the address there is, and pressing Save twice '
        'asks once', (tester) async {
      await ask(tester, address: _own);
      expect(find.text(_own), findsOneWidget);
      await save(tester);
      await save(tester);
      expect(trial.asked, [_own]);
      trial.answer(null);
      await tester.pumpAndSettle();
      expect(stored(), 'custom $_own');
    });

    testWidgets('on a TV the remote reaches the buttons from the field, and '
        '"Save anyway" beside them', (tester) async {
      await ask(tester, address: _own, preset: FormFactorPreset.tv);
      expectFocus('form.address');
      // The button under the middle of the field.
      await press(tester, 'D');
      expectFocus('form.save');
      await press(tester, 'L');
      expectFocus('form.cancel');
      await press(tester, 'R');
      expectFocus('form.save');
      await press(tester, 'O');
      trial.answer(DohFailureReason.noAnswer);
      await tester.pumpAndSettle();
      expectFocus('form.save');
      await press(tester, 'L');
      expectFocus('form.anyway');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(stored(), 'custom $_own');
    });
  });
}
