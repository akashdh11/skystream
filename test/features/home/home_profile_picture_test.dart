// The picture of the open profile at the end of Home's header (batch 1, drawings h0
// and h1): from two profiles on, in every form of the header, whole, after the
// provider, whose name gives way to it. With one profile nothing is there, and
// nothing is laid out for it. What it opens is profile_picture_test's.
//
// Every provider, title and name is made up.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show NfArtworkScope, NfContext, NfFace, PassThroughArtworkUrlResolver;
import 'package:sky_data/in_memory.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, findStop, focusedStopId, press;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/home/home_choice.dart';
import 'package:skystream/common/home/home_providers.dart';
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/profiles/profile_choice.dart';
import 'package:skystream/common/profiles/profiles.dart';
import 'package:skystream/common/widgets/wordmark.dart';
import 'package:skystream/features/home/home.dart';
import 'package:skystream/features/home/presentation/home_header_layout.dart';
import 'package:skystream/features/profiles/profiles.dart';

import '../../app/support/test_preferences.dart';
import '../../common/home/support/home_fakes.dart' show alphaBase;
import '../../support/app_golden.dart';
import '../../support/silent_cache_manager.dart';
import '../developer/support/fakes.dart' show FakeNavigator;
import 'support/home_screen_fakes.dart';

const _one = [Profile(id: Profile.firstId, position: 0, name: 'Akira')];
const _two = [
  ..._one,
  Profile(
    id: '000000000000000000000000000000a2',
    position: 1,
    name: 'Maya',
    picture: 'laugh',
  ),
];

/// The windows it is looked at in: every form of the header, and a small phone.
const _windows = <(FormFactorPreset, Size?)>[
  (FormFactorPreset.phonePortrait, null),
  (FormFactorPreset.phonePortrait, Size(320, 568)),
  (FormFactorPreset.phoneLandscape, null),
  (FormFactorPreset.tabletPortrait, null),
  (FormFactorPreset.tabletLandscape, null),
  (FormFactorPreset.desktop, null),
  (FormFactorPreset.desktopNarrow, null),
  (FormFactorPreset.tv, null),
];

/// Pumps Home, `Alpha` chosen, for [profiles], of whom the first is open: a TV
/// has asked who is there, and they have said so.
Future<InMemoryProfileStore> _pump(
  WidgetTester tester,
  List<Profile> profiles, {
  required FormFactorPreset preset,
  Size? size,
  double scale = 1,
  Locale? locale,
}) async {
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  addTearDown(tester.view.reset);
  final store = InMemoryProfileStore(profiles: profiles);
  final settings = await testPreferences();
  await pumpAppScreen(
    tester,
    ShellInsets(
      insets: switch (preset) {
        FormFactorPreset.phonePortrait || FormFactorPreset.desktopNarrow =>
          const EdgeInsetsDirectional.only(bottom: 84),
        FormFactorPreset.phoneLandscape ||
        FormFactorPreset.tabletPortrait ||
        FormFactorPreset.tabletLandscape ||
        FormFactorPreset.desktop => const EdgeInsetsDirectional.only(top: 80),
        FormFactorPreset.tv => const EdgeInsetsDirectional.only(start: 40),
      },
      child: NfArtworkScope(
        resolver: const PassThroughArtworkUrlResolver(),
        cacheManager: SilentCacheManager(),
        child: HomeScreen(
          openPicker: (context, {required choice}) async => null,
        ),
      ),
    ),
    preset: preset,
    locale: locale,
    overrides: [
      ...homeScreenOverrides(
        choice: HomeChosen(alphaBase.id),
        view: const AsyncData(HomeProviders([alphaBase])),
        feed: rowsFeed(),
        continueWatching: const [],
        navigator: FakeNavigator(),
        facts: preset.isTv ? tvMidFacts : homePhoneFacts,
      ),
      profileStoreProvider.overrideWithValue(store),
      preferencesProvider.overrideWithValue(settings),
      profileChoiceProvider.overrideWithValue(
        ProfileChoice()..make(Profile.firstId),
      ),
    ],
  );
  if (size != null) {
    tester.view.physicalSize = size * preset.devicePixelRatio;
  }
  for (var i = 0; i < 4; i++) {
    await tester.pump();
  }
  return store;
}

/// How far [rect] ends from the page's end, and starts from it.
({double end, double start}) _across(WidgetTester tester, Rect rect) {
  final context = tester.element(find.byType(HomeScreen));
  final width = MediaQuery.sizeOf(context).width;
  return Directionality.of(context) == TextDirection.ltr
      ? (end: width - rect.right, start: width - rect.left)
      : (end: rect.left, start: rect.right);
}

void main() {
  setUpAll(loadAppTestFonts);

  final picture = find.byType(ProfilePicture);
  final pill = findStop('home-pill');

  for (final (preset, size) in _windows) {
    final name = '${preset.name}${size == null ? '' : ' $size'}';
    testWidgets('it ends the line, whole, and the provider gives way: $name', (
      tester,
    ) async {
      for (final locale in const [Locale('en'), Locale('ar')]) {
        for (final scale in [1.0, 2.0]) {
          final reason = '$name $locale $scale';
          await _pump(
            tester,
            _one,
            preset: preset,
            size: size,
            scale: scale,
            locale: locale,
          );
          expect(picture, findsNothing, reason: reason);
          final alone = tester.getRect(pill);
          await tester.pumpWidget(const SizedBox.shrink());

          await _pump(
            tester,
            _two,
            preset: preset,
            size: size,
            scale: scale,
            locale: locale,
          );
          final context = tester.element(find.byType(HomeScreen));
          final layout = HomeHeaderLayout.of(context, hasPicture: true);
          final face = find.descendant(
            of: picture,
            matching: find.byType(NfFace),
          );
          expect(
            tester.getSize(face),
            Size.square(context.nf.sizes.buttonM),
            reason: reason,
          );
          final drawn = _across(tester, tester.getRect(face));
          final beside = _across(tester, tester.getRect(pill));
          expect(drawn.end, layout.sides.end, reason: reason);
          // Whatever the name is, it ends before the picture's box.
          expect(
            beside.end,
            greaterThanOrEqualTo(
              _across(tester, tester.getRect(picture)).start - 0.01,
            ),
            reason: reason,
          );
          if (layout.place?.beside ?? true) {
            expect(
              beside.end,
              closeTo(
                _across(tester, alone).end + ProfilePicture.extentOf(context),
                0.01,
              ),
              reason: reason,
            );
          }
          if (layout.form == HomeHeaderForm.title) {
            expect(
              _across(tester, tester.getRect(find.byType(Wordmark))).end,
              greaterThanOrEqualTo(beside.start),
              reason: reason,
            );
          }
          expect(tester.takeException(), isNull, reason: reason);
          await tester.pumpWidget(const SizedBox.shrink());
        }
      }
    });
  }

  testWidgets('it comes and goes with the second profile', (tester) async {
    final store = await _pump(
      tester,
      _one,
      preset: FormFactorPreset.phonePortrait,
    );
    expect(picture, findsNothing);
    final before = tester.getRect(pill);
    final made = await store.make(name: 'Maya');
    await tester.pump();
    await tester.pump();
    expect(picture, findsOneWidget);
    await store.remove(made.id);
    await tester.pump();
    await tester.pump();
    expect(picture, findsNothing);
    expect(tester.getRect(pill), before);
  });

  testWidgets('on a TV it is the last stop of the header, and Home is entered '
      'where it always was', (tester) async {
    await _pump(tester, _one, preset: FormFactorPreset.tv);
    final entry = focusedStopId();
    await press(tester, 'U');
    expect(focusedStopId(), 'home-pill');
    await press(tester, 'R');
    expect(focusedStopId(), 'home-pill');
    await tester.pumpWidget(const SizedBox.shrink());

    await _pump(tester, _two, preset: FormFactorPreset.tv);
    expect(focusedStopId(), entry);
    await press(tester, 'U');
    expect(focusedStopId(), 'home-pill');
    await press(tester, 'R');
    expect(focusedStopId(), ProfilePicture.stopId);
    await press(tester, 'L');
    expect(focusedStopId(), 'home-pill');
    await press(tester, 'RD');
    expect(focusedStopId(), entry);
  });
}
