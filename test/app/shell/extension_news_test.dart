// What a pass in the background brought (plan 6C-12, R14): one toast, with
// names for one or two and a number beyond, none for failures or for nothing,
// behind the player until it closes, and safe with what a stranger calls their
// work.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show NfTheme, NfToastHost, loadNfFonts;
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_test/sky_test.dart' show FormFactorPreset, pumpNf;
import 'package:skystream/app/shell/extension_news.dart';
import 'package:skystream/common/l10n/app_localizations_delegates.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

CatalogUpdateReport _brought({
  List<String> updated = const [],
  Map<String, List<String>> fresh = const {},
  List<CatalogError> failures = const [],
  ExtensionSystem system = ExtensionSystem.skystream,
}) => CatalogUpdateReport([
  CatalogSystemReport(
    system: system,
    updated: updated,
    newPlugins: fresh,
    failures: failures,
  ),
]);

/// What the toast says, its title first.
List<String>? _said(
  CatalogUpdateReport report, {
  String locale = 'en',
  TextDirection page = TextDirection.ltr,
}) {
  final toast = extensionNews(
    lookupAppLocalizations(Locale(locale)),
    report,
    page: page,
  );
  return toast == null ? null : [?toast.title, toast.message];
}

void main() {
  setUpAll(loadNfFonts);

  group('the words:', () {
    void says(String what, CatalogUpdateReport report, List<String>? said) =>
        test(what, () => expect(_said(report), said));

    says('nothing brought', _brought(), null);
    says(
      'failures alone',
      _brought(
        failures: [
          const CatalogUnexpected(
            system: ExtensionSystem.skystream,
            subject: 'x',
          ),
        ],
      ),
      null,
    );
    says('one update', _brought(updated: ['Films']), ['Updated Films']);
    says('two updates', _brought(updated: ['Films', 'Shows']), [
      'Updated Films and Shows',
    ]);
    says('three updates', _brought(updated: ['a', 'b', 'c']), [
      '3 providers updated',
    ]);
    says(
      'one new',
      _brought(
        fresh: {
          'Picks': ['Films'],
        },
      ),
      ['New provider: Films'],
    );
    says(
      'two new, of two repositories',
      _brought(
        fresh: {
          'Picks': ['Films'],
          'More': ['Shows'],
        },
      ),
      ['New providers: Films and Shows'],
    );
    says(
      'both',
      _brought(
        updated: ['Films'],
        fresh: {
          'Picks': ['a', 'b', 'c'],
        },
      ),
      ['Updated Films', '3 new providers'],
    );
    const cloud = ExtensionSystem.cloudstream;
    says(
      "CloudStream's, which are extensions",
      _brought(
        system: cloud,
        updated: ['a', 'b', 'c'],
        fresh: {
          'Picks': ['Films'],
        },
      ),
      ['3 extensions updated', 'New extension: Films'],
    );
    says(
      "CloudStream's and SkyStream's together",
      CatalogUpdateReport([
        ..._brought(updated: ['a', 'b']).systems,
        ..._brought(
          system: cloud,
          updated: ['c'],
          fresh: {
            'Picks': ['d', 'e'],
          },
        ).systems,
      ]),
      ['3 extensions updated', 'New extensions: d and e'],
    );
    says(
      "SkyStream's beside a CloudStream that brought nothing",
      CatalogUpdateReport([
        ..._brought(updated: ['a', 'b', 'c']).systems,
        ..._brought(system: cloud).systems,
      ]),
      ['3 providers updated'],
    );
    says(
      'two updates of which one has no name',
      _brought(updated: ['Films', ' ']),
      ['2 providers updated'],
    );
  });

  test("a stranger's name is one short line, keeps its own direction and shows "
      'no address', () {
    final [long] = _said(_brought(updated: ['Films\n${'x' * 300}']))!;
    expect(long, startsWith('Updated Films xxx'));
    expect(long.length, lessThan(50));

    expect(_said(_brought(updated: ['أفلام'])), ['Updated \u2068أفلام\u2069']);

    final [address] = _said(
      _brought(updated: ['at https://a.test/k3y7q2m9x/m.json']),
    )!;
    expect(address.contains('k3y7q2m9x'), isFalse);
  });

  test('in every language it is translated to, all of it is', () {
    const some = [
      ['F'],
      ['F', 'S'],
      ['F', 'S', 'T'],
    ];
    final reports = [
      for (final system in [
        ExtensionSystem.skystream,
        ExtensionSystem.cloudstream,
      ])
        for (final names in some) ...[
          _brought(system: system, updated: names),
          _brought(system: system, fresh: {'p': names}),
        ],
    ];
    for (final locale in ['hi', 'kn']) {
      for (final report in reports) {
        final said = _said(report, locale: locale)!;
        expect(said, isNot(_said(report)));
        expect(said.single, anyOf(contains('F'), contains('3')));
      }
    }
  });

  testWidgets('it stands over the screen, waits while the player is open, and '
      'is told once', (tester) async {
    final playerOnTop = ValueNotifier(false);
    addTearDown(playerOnTop.dispose);
    await pumpNf(
      tester,
      const SizedBox.expand(),
      preset: FormFactorPreset.phonePortrait,
      theme: NfTheme.build(device: FormFactorPreset.phonePortrait.device),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      around: (navigator) =>
          NfToastHost(suppressed: playerOnTop, child: navigator),
    );
    final context = tester
        .state<NavigatorState>(find.byType(Navigator))
        .context;
    Future<void> passes(Duration time) async {
      await tester.pump(time);
      await tester.pump(const Duration(milliseconds: 400));
    }

    final said = find.text('Updated Films');
    playerOnTop.value = true;
    tellExtensionNews(context, _brought(updated: ['Films']));
    await passes(const Duration(minutes: 5));
    expect(said, findsNothing);

    playerOnTop.value = false;
    await tester.pump();
    await passes(Duration.zero);
    expect(said, findsOneWidget);
    await passes(const Duration(seconds: 10));
    expect(said, findsNothing);

    tellExtensionNews(context, _brought());
    tellExtensionNews(context, null);
    tellExtensionNews(null, _brought(updated: ['Films']));
    await passes(Duration.zero);
    expect(said, findsNothing);
  });
}
