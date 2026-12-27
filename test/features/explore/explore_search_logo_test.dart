// The logo of the first result of Explore's search (the owner, 27 December 2026): one
// request to TMDB, once the results have stood still, ended with who asked for it, and
// kept a while. TMDB is the app's client over a scripted network.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show TmdbKind, TmdbTitle;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_test/sky_test.dart' show ScriptedAnswer;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/features/explore/application/explore_search_logo.dart';

import '../../app/support/test_preferences.dart';
import '../../support/search_fakes.dart' show KeyedTmdb;

const _title = TmdbTitle(TmdbKind.movie, 8);

ScriptedAnswer get _details => ScriptedAnswer.json(const {
  'id': 8,
  'title': 'Harbor',
  'images': {
    'logos': [
      {'iso_639_1': 'en', 'file_path': '/harbor.png'},
    ],
  },
});

Future<(ProviderContainer, KeyedTmdb)> _open(WidgetTester tester) async {
  final tmdb = KeyedTmdb();
  final container = ProviderContainer(
    overrides: [
      tmdb.override,
      preferencesProvider.overrideWithValue(await testPreferences({})),
    ],
  );
  addTearDown(container.dispose);
  return (container, tmdb);
}

void main() {
  final logo = exploreSearchLogoProvider(_title);

  testWidgets('is asked for once, after a rest, and kept a while', (
    tester,
  ) async {
    final (container, tmdb) = await _open(tester);
    tmdb.adapter
      ..enqueue(_details)
      ..enqueue(_details);
    var shown = container.listen(logo, (_, _) {});
    await tester.pump(const Duration(milliseconds: 599));
    expect(tmdb.adapter.calls, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    await tester.pump();
    expect(shown.read().value, endsWith('/harbor.png'));
    expect(tmdb.adapter.calls, hasLength(1));

    // Other results came, with the same title first.
    shown.close();
    await tester.pump(const Duration(seconds: 30));
    shown = container.listen(logo, (_, _) {});
    expect(shown.read().value, endsWith('/harbor.png'));
    await tester.pump(kSearchLogoKept);
    expect(shown.read().value, endsWith('/harbor.png'));

    shown.close();
    await tester.pump(kSearchLogoKept);
    await tester.pump();
    expect(container.read(logo.exists), isFalse);
    expect(tmdb.adapter.calls, hasLength(1));
  });

  testWidgets('is asked for again in another language, though it is kept', (
    tester,
  ) async {
    final (container, tmdb) = await _open(tester);
    tmdb.adapter
      ..enqueue(_details)
      ..enqueue(_details);
    var shown = container.listen(logo, (_, _) {});
    await tester.pump(kSearchLogoRest);
    await tester.pump();
    await tester.pump();
    expect(tmdb.adapter.calls, hasLength(1));
    shown.close();
    await tester.pump();

    await container
        .read(preferencesProvider)
        .set(PrefKeys.exploreLanguage, 'hi-IN');
    await tester.pump();
    shown = container.listen(logo, (_, _) {});
    await tester.pump(kSearchLogoRest);
    await tester.pump();
    await tester.pump();
    expect(shown.read().value, endsWith('/harbor.png'));
    expect(tmdb.adapter.calls, hasLength(2));
    expect(
      tmdb.adapter.calls.last.uri.queryParameters['include_image_language'],
      contains('hi'),
    );
  });

  testWidgets('is not asked for when the results go before the rest is over', (
    tester,
  ) async {
    final (container, tmdb) = await _open(tester);
    final shown = container.listen(logo, (_, _) {});
    await tester.pump(const Duration(milliseconds: 400));
    shown.close();
    await tester.pump(const Duration(seconds: 2));
    expect(tmdb.adapter.calls, isEmpty);
    expect(container.read(logo.exists), isFalse);
  });

  testWidgets('is none when TMDB fails, and is asked for again', (
    tester,
  ) async {
    final (container, tmdb) = await _open(tester);
    tmdb.adapter
      ..enqueue(ScriptedAnswer.json(const {}, status: 404))
      ..enqueue(_details);
    var shown = container.listen(logo, (_, _) {});
    await tester.pump(kSearchLogoRest);
    await tester.pump();
    await tester.pump();
    expect(shown.read().hasValue, isTrue);
    expect(shown.read().value, isNull);
    shown.close();
    await tester.pump(const Duration(seconds: 1));
    shown = container.listen(logo, (_, _) {});
    await tester.pump(kSearchLogoRest);
    await tester.pump();
    await tester.pump();
    expect(shown.read().value, endsWith('/harbor.png'));
  });
}
