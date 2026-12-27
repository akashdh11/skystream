// "Play on …" at the TV: what a phone sent is looked for here, and its page opens
// to play it. The screen says how that goes, for it can take half a minute.
import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/app/remote/remote_overrides.dart';
import 'package:skystream/common/browse/shared_title.dart';
import 'package:skystream/common/browse/title_seeds.dart';
import 'package:skystream/common/extensions/shared_title_finder.dart';
import 'package:skystream/common/extensions/sources_request.dart';
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/common/playback/running_film.dart';
import 'package:skystream/features/remote/application/remote_app.dart';
import 'package:skystream/features/title/presentation/title_screen.dart';

import '../../support/fake_running_film.dart';
import '../../support/pump_router_app.dart';

const _harbor = SharedTitle(name: 'Glass Harbor', isFilm: true);
const _onTmdb = SharedTitle(name: 'Paper Lighthouse', isFilm: true, tmdbId: 77);
const _looking = 'Looking for Glass Harbor…';

void main() {
  late _Finder finder;
  late RouterHarness app;

  Future<RemoteApp> tv(WidgetTester tester) async {
    app = await pumpRouterApp(
      tester,
      preset: FormFactorPreset.tv,
      overrides: [
        ...remoteOverrides(),
        sharedTitleFinderProvider.overrideWith((ref) => finder = _Finder()),
      ],
    );
    return app.container.read(remoteAppProvider);
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  TitleScreen? page(WidgetTester tester) =>
      tester.widgetList<TitleScreen>(find.byType(TitleScreen)).lastOrNull;

  testWidgets('it plays where one of the extensions here has it', (
    tester,
  ) async {
    final here = await tv(tester);
    const left = (place: Duration(minutes: 31), atMs: 7000);
    here.play(_harbor, left: left);
    await settle(tester);
    expect(find.text(_looking), findsOneWidget);
    expect(page(tester), isNull);

    finder.asked.single.found.complete(_found('Glass Harbor'));
    await tester.idle();
    // The page takes it as it is first built.
    final seeds = app.container.read(titleSeedsProvider);
    final seed = seeds.take(_target('Glass Harbor'))!;
    expect(seed.isAsked, isTrue);
    expect(seed.left, left);
    seeds.put(seed);
    await settle(tester);
    expect(page(tester)!.target, _target('Glass Harbor'));
    expect(page(tester)!.autoPlay, isTrue);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('one for adults opens, and plays only when somebody presses', (
    tester,
  ) async {
    final here = await tv(tester);
    here.play(_harbor);
    finder.asked.single.found.complete(
      _found('Glass Harbor', opensByItself: false),
    );
    await settle(tester);
    expect(page(tester)!.autoPlay, isFalse);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('where nobody has it, its page on TMDB opens, or the TV '
      'says so', (tester) async {
    final here = await tv(tester);
    here.play(_harbor);
    await settle(tester);
    finder.asked.single.found.complete(null);
    await settle(tester);
    expect(find.text(_looking), findsNothing);
    expect(
      find.text('None of your extensions has Glass Harbor.'),
      findsOneWidget,
    );
    expect(page(tester), isNull);
    await tester.pump(const Duration(seconds: 6));

    here.play(_onTmdb);
    finder.asked.last.found.complete(null);
    await settle(tester);
    expect(page(tester)!.target, _onTmdb.onTmdb);
    expect(page(tester)!.autoPlay, isFalse);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('the title that is sent next takes the place of it', (
    tester,
  ) async {
    final here = await tv(tester);
    here
      ..play(_harbor)
      ..play(_onTmdb);
    final [first, second] = finder.asked;
    expect(first.under!.isCancelled, isTrue);
    expect(second.under!.isCancelled, isFalse);
    // A search that found it in the same moment.
    first.found.complete(_found('Glass Harbor'));
    await settle(tester);
    expect(page(tester), isNull);
    second.found.complete(_found('Paper Lighthouse'));
    await settle(tester);
    expect(page(tester)!.target, _target('Paper Lighthouse'));
    await tester.pump(const Duration(seconds: 12));
  });

  testWidgets('the film that plays goes first, and its page with it', (
    tester,
  ) async {
    final here = await tv(tester);
    final films = app.container.read(runningFilmProvider);
    final film = _Slow(films);
    films.came(film);
    await tester.pump();

    here.play(_harbor);
    await settle(tester);
    expect(film.done, isEmpty, reason: 'it plays while nothing is found');
    finder.asked.single.found.complete(_found('Glass Harbor'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(film.done, ['leave']);
    expect(page(tester), isNull);
    await settle(tester);
    expect(films.value, isNull);
    expect(page(tester)!.target, _target('Glass Harbor'));
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('nothing opens over a film that somebody has started '
      'meanwhile', (tester) async {
    final here = await tv(tester);
    here.play(_harbor);
    final films = app.container.read(runningFilmProvider);
    final film = _Slow(films);
    films.came(film);
    await tester.pump();
    finder.asked.single.found.complete(_found('Glass Harbor'));
    await settle(tester);
    expect(film.done, isEmpty);
    expect(page(tester), isNull);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('nothing opens once the app has left the screen', (tester) async {
    final here = await tv(tester);
    here.play(_harbor);
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    finder.asked.single.found.complete(_found('Glass Harbor'));
    await settle(tester);
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await settle(tester);
    expect(page(tester), isNull);
    await tester.pump(const Duration(seconds: 6));
  });
}

ProviderTitle _target(String name) => ProviderTitle(
  const ExtensionId(ExtensionSystem.skystream, 'com.example.films'),
  'https://films.test/${name.length}',
  name: name,
);

MultimediaItem _item(String name) =>
    MultimediaItem(title: name, url: '', posterUrl: '');

FoundTitle _found(String name, {bool opensByItself = true}) => FoundTitle(
  _target(name),
  SourcesRequest(
    title: LoadedTitle(
      _item(name),
      const ProviderOrigin(
        plugin: ExtensionId(ExtensionSystem.skystream, 'com.example.films'),
      ),
    ),
  ),
  opensByItself: opensByItself,
);

final class _Asked {
  _Asked(this.under);

  final CallScope? under;
  final found = Completer<FoundTitle?>();
}

final class _Finder extends Fake implements SharedTitleFinder {
  final asked = <_Asked>[];

  @override
  Future<FoundTitle?> find(
    SharedTitle what, {
    CallScope? under,
    Duration limit = const Duration(seconds: 30),
  }) {
    final it = _Asked(under);
    asked.add(it);
    return it.found.future;
  }
}

/// A film whose page takes a moment to go.
final class _Slow extends FakeRunningFilm {
  _Slow(this._films)
    : super(FilmNow(item: _item('Tin Rocket'), length: Duration.zero));

  final RunningFilms _films;

  @override
  void leave() {
    super.leave();
    Timer(const Duration(milliseconds: 400), () => _films.went(this));
  }
}
