// Plan 3K, Task 3K-5 (Rulings 3K-13, 3K-16 and 3K-18): what the title page says
// where TMDB or AniList gives it less than a title.
//
// A TMDB title with no TMDB key says so and leads to the form for one, with no
// Retry, and a refused key says so; a TMDB or an AniList title with no details says so in its own words, a
// Stremio title in its own; an AniList title shown from AniList's own details
// says why it has nothing to play. Each shows at once under Reduce Motion, in
// both directions.

import 'package:flutter/semantics.dart' show debugSemanticsDisableAnimations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart'
    show InitialFocus, NfEmptyState, NfIcons, NfTextField, NfToastHost, tvPx;
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart'
    show AniListNotFound, TmdbNoKey, TmdbNotFound, TmdbRefused;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/features/title/application/title_view_state.dart';
import 'package:skystream/features/title/presentation/episode_list.dart'
    show EpisodeList;
import 'package:skystream/features/title/title.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../app/support/test_preferences.dart' show testPreferences;
import '../../support/app_golden.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';
import 'support/title_screen_support.dart';

final _l10n = AppLocalizationsEn();

/// The line that says why an AniList title has no direct links, in the place of
/// their card (plan 3K, Ruling 3K-16; 4D-R8).
final Finder _noSources = find.byKey(
  const ValueKey<String>('title-no-direct-links'),
);

/// The sentence of a TMDB or an AniList title without its details, in the place of
/// its text (4D-R5).
final Finder _notice = find.byKey(const ValueKey<String>('title-notice'));

/// The empty state that says the page's state, in place of the title.
NfEmptyState _message(WidgetTester tester) =>
    tester.widget<NfEmptyState>(find.byType(NfEmptyState));

/// Presses [stop], sees the form for a TMDB key, and closes it.
Future<void> _seesTheKeyForm(WidgetTester tester, String stop) async {
  await tester.tap(findStop(stop));
  await tester.pumpAndSettle();
  expect(find.byType(NfTextField), findsOneWidget);
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
  expect(find.byType(NfTextField), findsNothing);
}

/// The form for a key says with a toast what became of it.
Widget _withToasts(Widget screen) => NfToastHost(
  suppressed: const AlwaysStoppedAnimation<bool>(false),
  child: screen,
);

void main() {
  setUpAll(loadAppTestFonts);

  // -- TMDB's and AniList's states (plan 3K, Task 3K-5) ---------------------

  // Rulings 3K-14 and 3K-16: a key's state is no failure, so there is no Retry:
  // nothing can be retried until the key changes, and that is what it offers
  // (6E-R11). A refused key is an error, a missing one is not. The page says it in
  // the text's place, and keeps Find sources (4D-R5).
  testWidgets(
    'a TMDB title that needs a key says so and opens the form for one, '
    'with no Retry; a refused key says that one',
    (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.tv,
      ]) {
        for (final (failure, line, error) in [
          (const TmdbNoKey(), 'This title needs a TMDB key', false),
          (const TmdbRefused(), 'TMDB refused the key', true),
        ]) {
          final what = '${preset.name}, $failure';
          final service = FakeTitleService();
          final (:target, :view) = targetOf(tmdbLoaded());
          await pumpTitlePage(
            tester,
            service: service,
            view: view,
            target: target,
            preset: preset,
            more: [
              preferencesProvider.overrideWithValue(await testPreferences()),
            ],
            around: _withToasts,
          );
          service.loads.single.fail(failure);
          await answerLoad(tester, service, null, alreadyAnswered: true);
          expect(
            pageStateOf(tester),
            TitleNeedsTmdbKey(refused: error, name: 'Stand-in Film 1'),
            reason: what,
          );
          expect(find.text(line), findsOneWidget, reason: what);
          expect(tester.widget<Text>(_notice).data, line, reason: what);
          expect(findStop('title-retry'), findsNothing, reason: what);
          expect(
            find.descendant(
              of: pageHeader,
              matching: find.text('Stand-in Film 1'),
            ),
            findsOneWidget,
            reason: "$what: the target's name heads the page",
          );
          expect(builtStopIds(), {
            if (!preset.isTv) 'title-back',
            'title-find-streams',
            'title-key',
            // Its name is known, so the providers are asked for it all the same
            // (4D-R6).
            extensionsStop,
          }, reason: what);
          expect(find.text('Enter a TMDB key'), findsOneWidget, reason: what);
          await _seesTheKeyForm(tester, 'title-key');
        }
      }
    },
  );

  // Ruling 3K-13: TitleNotDescribed keeps its meaning, "no details came",
  // and the screen words it by the target: TMDB or AniList no longer has the
  // title (Ruling 3K-14), or no add-on had a Stremio title's meta.
  testWidgets('a TMDB or an AniList title with no details says so in its own '
      "words; a Stremio title's keeps its own", (tester) async {
    const noDetails = 'There are no details for this title';
    const notDescribed = 'No add-on could describe this title';
    for (final (subject, failure, line, other)
        in <(LoadedTitle, Object?, String, String)>[
          (tmdbLoaded(), const TmdbNotFound(), noDetails, notDescribed),
          (aniListLoaded(), const AniListNotFound(), noDetails, notDescribed),
          (stremioLoaded(), null, notDescribed, noDetails),
        ]) {
      final what = '${subject.origin.runtimeType}';
      final service = FakeTitleService();
      final (:target, :view) = targetOf(subject);
      await pumpTitlePage(tester, service: service, view: view, target: target);
      if (failure == null) {
        service.loads.single.answer(null);
      } else {
        service.loads.single.fail(failure);
      }
      await showChange(tester);
      expect(
        pageStateOf(tester),
        TitleNotDescribed(name: subject.item.title),
        reason: what,
      );
      expect(find.text(line), findsOneWidget, reason: what);
      expect(find.text(other), findsNothing, reason: what);
      if (target is StremioTitle) {
        expect(_message(tester).icon, NfIcons.film, reason: what);
        expect(_message(tester).error, isFalse, reason: what);
      } else {
        expect(tester.widget<Text>(_notice).data, line, reason: what);
      }
      expect(findStop('title-retry'), findsOneWidget, reason: what);
    }
  });

  // Ruling 3K-16: an AniList title shown from AniList's own details says why
  // it has no direct links where their card would be (4D-R8), in the page's
  // quieter ink, and that is no stop. It has no Play and no episodes.
  // Plan 3F (Task 3F-5; Ruling 3F-35) adds TMDB's 403, tmdbUnreachable.
  testWidgets('an AniList title with nothing to play shows its details and '
      'why, with no Play', (tester) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tv,
    ]) {
      for (final (why, line) in [
        (
          AniListNoSources.notLinked,
          "This anime isn't linked to TMDB, so no more sources can be found.",
        ),
        (
          AniListNoSources.tmdbUnreachable,
          "Couldn't reach TMDB, so no more sources can be found.",
        ),
      ]) {
        final what = '${preset.name}, ${why.name}';
        final service = FakeTitleService();
        final anime = datedAnime(why: why);
        final (:target, :view) = targetOf(anime);
        await pumpTitlePage(
          tester,
          service: service,
          view: view,
          target: target,
          preset: preset,
          more: sourcesOverrides(FakeSourcesCalls()),
        );
        await answerLoad(tester, service, anime);
        expect(_noSources, findsOneWidget, reason: what);
        expect(tester.widget<Text>(_noSources).data, line, reason: what);
        expect(find.text('2021'), findsOneWidget, reason: what);
        expect(
          find.text("A made-up anime, as AniList's stand-in serves it."),
          findsOneWidget,
          reason: what,
        );
        expect(findStop('title-play'), findsNothing, reason: what);
        expect(find.byType(EpisodeList), findsNothing, reason: what);
        expect(find.text('Episodes'), findsNothing, reason: what);
        expect(builtStopIds(), {
          if (!preset.isTv) 'title-back',
          'title-find-streams',
          'title-bookmark',
          'title-menu',
        }, reason: '$what: the note is no stop');
        if (preset.isTv) {
          expectFocus('title-find-streams');
        } else {
          // Nor does the page name a first stop that never comes, as Play.
          final initial = find.descendant(
            of: find.byType(TitleScreen),
            matching: find.byType(InitialFocus),
          );
          expect(
            tester.widget<InitialFocus>(initial).stopId,
            'title-find-streams',
            reason: what,
          );
        }
        final t = tokensOf(tester);
        expect(
          tester.widget<Text>(_noSources).style,
          t.typography.caption.copyWith(color: t.colors.text2),
          reason: what,
        );
        final year = tester.getRect(find.text('2021'));
        final note = tester.getRect(_noSources);
        expect(note.top, greaterThan(year.bottom), reason: what);
        if (preset.isTv) {
          // Under the sources' heading: nothing else stands there, as nobody but
          // add-ons and scrapers is on.
          expect(
            windowOf(tester).width - note.right,
            greaterThanOrEqualTo(t.spacing.gutter),
            reason: what,
          );
          final heading = tester.getRect(
            find
                .ancestor(
                  of: find.text(_l10n.availableSources),
                  matching: find.byType(Row),
                )
                .first,
          );
          // In the card's room, which on a TV is 24 px of the drawing, from the
          // edge of the heading's glyph.
          expect(note.left, heading.left + tvPx(24), reason: what);
          expect(note.top, greaterThan(heading.bottom), reason: what);
        } else {
          // In the card's room, whose edge is at the gutter.
          expect(note.left, t.spacing.gutter + t.spacing.s16, reason: what);
        }
      }
    }
  });

  testWidgets(
    'an AniList title that has none for want of a TMDB key says so in '
    'the place of their card, and opens the form for one',
    (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.tv,
      ]) {
        for (final (why, line) in [
          (
            AniListNoSources.needsTmdbKey,
            'The app has no TMDB key, so no more sources can be found.',
          ),
          (
            AniListNoSources.tmdbKeyRefused,
            'TMDB refused the key, so no more sources can be found.',
          ),
        ]) {
          final what = '${preset.name}, ${why.name}';
          final service = FakeTitleService();
          final anime = datedAnime(why: why);
          final (:target, :view) = targetOf(anime);
          await pumpTitlePage(
            tester,
            service: service,
            view: view,
            target: target,
            preset: preset,
            more: [
              ...sourcesOverrides(FakeSourcesCalls()),
              preferencesProvider.overrideWithValue(await testPreferences()),
            ],
            around: _withToasts,
          );
          await answerLoad(tester, service, anime);
          expect(_noSources, findsNothing, reason: what);
          expect(find.text(line), findsOneWidget, reason: what);
          expect(find.text('Enter a TMDB key'), findsOneWidget, reason: what);
          expect(builtStopIds(), {
            if (!preset.isTv) 'title-back',
            'title-find-streams',
            'title-bookmark',
            'title-menu',
            'title-direct-links',
          }, reason: what);
          await _seesTheKeyForm(tester, 'title-direct-links');
        }
      }
    },
  );

  // Every UI task tests right to left and Reduce Motion (Global
  // Constraints): each of Task 3K-5's states shows in the frame it lands,
  // with nothing animating, in both directions; an AniList title's line
  // starts at the start edge.
  testWidgets('every new state shows at once under Reduce Motion, with '
      'nothing animating', (tester) async {
    // As the frame's ring test reads it (1E Ruling 29; 1C Ruling 144).
    debugSemanticsDisableAnimations = false;
    addTearDown(() => debugSemanticsDisableAnimations = null);
    for (final locale in [null, const Locale('ar')]) {
      final l10n = lookupAppLocalizations(locale ?? const Locale('en'));
      for (final (subject, failure, line) in <(LoadedTitle, Object?, String)>[
        (tmdbLoaded(), const TmdbNoKey(), l10n.titleNeedsTmdbKey),
        (tmdbLoaded(), const TmdbRefused(), l10n.titleTmdbKeyRefused),
        (tmdbLoaded(), const TmdbNotFound(), l10n.titleNoDetails),
        (datedAnime(), null, l10n.titleNoDirectNotLinked),
      ]) {
        final what = '${locale ?? 'en'}, $line';
        final service = FakeTitleService();
        final (:target, :view) = targetOf(subject);
        await pumpTitlePage(
          tester,
          service: service,
          view: view,
          target: target,
          locale: locale,
          reduceMotion: true,
          more: sourcesOverrides(FakeSourcesCalls()),
        );
        expect(tester.hasRunningAnimations, isFalse, reason: what);
        if (failure == null) {
          service.loads.single.answer(subject);
        } else {
          service.loads.single.fail(failure);
        }
        failure == null ? await letLand(tester) : await showChange(tester);
        // As it lands: there, and nothing animating.
        expect(find.text(line), findsOneWidget, reason: what);
        expect(tester.hasRunningAnimations, isFalse, reason: what);
        if (failure == null) {
          final width = windowOf(tester).width;
          final note = tester.getRect(_noSources);
          expect(
            locale == null ? note.left : width - note.right,
            tokensOf(tester).spacing.gutter + tokensOf(tester).spacing.s16,
            reason: what,
          );
        }
        expect(tester.takeException(), isNull, reason: what);
      }
    }
  });

  // Ruling 3K-17's Hindi and Kannada, verbatim: the translation ratchet
  // checks only that each key is there, and the cases above read English
  // (Task 3K-5's review, m1).
  test("the four strings read Ruling 3K-17's Hindi and Kannada", () {
    final hi = lookupAppLocalizations(const Locale('hi'));
    final kn = lookupAppLocalizations(const Locale('kn'));
    // Its table, a row a key: the key, then its Hindi and its Kannada.
    for (final (key, inHindi, inKannada, hindi, kannada) in [
      (
        'titleNeedsTmdbKey',
        hi.titleNeedsTmdbKey,
        kn.titleNeedsTmdbKey,
        'इस टाइटल के लिए TMDB कुंजी चाहिए',
        'ಈ ಶೀರ್ಷಿಕೆಗೆ TMDB ಕೀ ಬೇಕು',
      ),
      (
        'titleTmdbKeyRefused',
        hi.titleTmdbKeyRefused,
        kn.titleTmdbKeyRefused,
        'TMDB ने कुंजी अस्वीकार कर दी',
        'TMDB ಕೀಯನ್ನು ತಿರಸ್ಕರಿಸಿತು',
      ),
      (
        'titleNoDetails',
        hi.titleNoDetails,
        kn.titleNoDetails,
        'इस टाइटल का कोई विवरण नहीं है',
        'ಈ ಶೀರ್ಷಿಕೆಗೆ ಯಾವುದೇ ವಿವರಗಳಿಲ್ಲ',
      ),
      (
        'titleNotLinked',
        hi.titleNotLinked,
        kn.titleNotLinked,
        'यह एनीमे TMDB से जुड़ा नहीं है, इसलिए कोई स्रोत नहीं मिल सकता',
        'ಈ ಅನಿಮೆ TMDB ಗೆ ಲಿಂಕ್ ಆಗಿಲ್ಲ, ಆದ್ದರಿಂದ ಯಾವುದೇ ಮೂಲಗಳು ಸಿಗುವುದಿಲ್ಲ',
      ),
    ]) {
      expect(inHindi, hindi, reason: 'hi: $key');
      expect(inKannada, kannada, reason: 'kn: $key');
    }
  });

  // Plan 3F (Task 3F-5): titleTmdbUnreachable, the note for TMDB's 403,
  // verbatim, as the four above read Ruling 3K-17's.
  test("titleTmdbUnreachable reads Ruling 3F-20's Hindi and Kannada", () {
    final hi = lookupAppLocalizations(const Locale('hi'));
    final kn = lookupAppLocalizations(const Locale('kn'));
    expect(
      hi.titleTmdbUnreachable,
      'TMDB तक नहीं पहुँचा जा सका, इसलिए कोई स्रोत नहीं मिल सकता',
    );
    expect(
      kn.titleTmdbUnreachable,
      'TMDB ಅನ್ನು ತಲುಪಲು ಸಾಧ್ಯವಾಗಲಿಲ್ಲ, ಆದ್ದರಿಂದ ಯಾವುದೇ ಮೂಲಗಳು ಸಿಗುವುದಿಲ್ಲ',
    );
  });
}
