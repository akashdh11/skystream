// What the tests of PlayerRouteHost share: the launch they open it with, the
// app's localisations, the one ProviderScope above the app, and an app whose
// home page opens the host on a pushed route, as the router does.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart' show WidgetTester;
import 'package:nightfall/nightfall.dart' show NfScrollBehavior, NfTheme;
import 'package:sky_core/sky_core.dart' show MultimediaItem, PlayerLaunch;
import 'package:sky_test/sky_test.dart' show FormFactorPreset, pumpNf;
import 'package:skystream/app/router/player_route_host.dart';
import 'package:skystream/app/router/player_screen_builder.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What every test opens the host with.
final hostLaunch = PlayerLaunch(
  item: MultimediaItem(
    title: 'Clip',
    url: 'https://example.com/a.mp4',
    posterUrl: '',
    provider: 'Remote',
  ),
  videoUrl: 'https://example.com/a.mp4',
);

/// The app's localisations, for [pumpNf].
const hostL10n = (
  delegates: AppLocalizations.localizationsDelegates,
  locales: AppLocalizations.supportedLocales,
);

/// The one `ProviderScope`, above the app, for [pumpNf]'s `above`.
///
/// A pushed route is a sibling of the home page, not below it, so a scope
/// inside `home:` would not reach it (1E Ruling 32). It takes the overrides as
/// a parameter and never as a literal list in a `ProviderScope`, which is what
/// the Riverpod lint reads as a scope that is not the root (1E Ruling 35).
Widget Function(Widget app) hostScope(List<Override> overrides) =>
    (app) => ProviderScope(overrides: overrides, child: app);

/// Pumps an app whose home page has an "open" button, autofocused, that pushes
/// `PlayerRouteHost(launch: hostLaunch)` on a route, as the router does.
///
/// The player is a stand-in that gives [seen] its context and shows [screen],
/// nothing without one, and [overrides] are added to the scope's. The app's `MediaQuery` is changed above the routes by
/// [app], the way a shell or the text scaling changes it; without it the top
/// padding is 48 dp and the scroll behaviour is Nightfall's, so a host that
/// passed either on would show.
Future<void> pumpHost(
  WidgetTester tester, {
  required void Function(BuildContext) seen,
  Widget? screen,
  FormFactorPreset preset = FormFactorPreset.tv,
  List<Override> overrides = const [],
  MediaQueryData Function(MediaQueryData app)? app,
}) => pumpNf(
  tester,
  Builder(
    builder: (c) => TextButton(
      autofocus: true,
      onPressed: () => Navigator.of(c).push(
        MaterialPageRoute<void>(
          builder: (_) => PlayerRouteHost(launch: hostLaunch),
        ),
      ),
      child: const Text('open'),
    ),
  ),
  above: hostScope([
    playerScreenBuilderProvider.overrideWithValue(
      (l) => Builder(
        builder: (c) {
          seen(c);
          return screen ?? const SizedBox.expand();
        },
      ),
    ),
    ...overrides,
  ]),
  preset: preset,
  theme: NfTheme.build(device: preset.device),
  localizationsDelegates: hostL10n.delegates,
  supportedLocales: hostL10n.locales,
  around: (navigator) => ScrollConfiguration(
    behavior: const NfScrollBehavior(),
    child: Builder(
      builder: (c) => MediaQuery(
        data: (app ?? _topPadding)(MediaQuery.of(c)),
        child: navigator,
      ),
    ),
  ),
);

MediaQueryData _topPadding(MediaQueryData app) =>
    app.copyWith(padding: const EdgeInsets.only(top: 48));
