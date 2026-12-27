/// What the tests of the sources panel (plan 4A, Task 4A-7a) share: a page
/// that opens it, over calls and tests of links that a test answers by hand.
library;

import 'package:flutter/services.dart' show LogicalKeyboardKey, SystemChannels;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show AsyncData, ProviderListenableSelect, ProviderScope, StreamProvider;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart'
    show NfTheme, NfToastController, NfToastHost;
import 'package:sky_core/sky_core.dart' show Episode, ExtensionId;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, TestStop, findStop, press, pumpNf;
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/common/extensions/debrid_service.dart'
    show DebridConfig, debridServiceProvider, debridSettingsProvider;
import 'package:skystream/common/extensions/host_checks.dart'
    show hostChecksProvider;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProviders, searchableProvidersProvider;
import 'package:skystream/common/extensions/sources_calls.dart'
    show sourcesCallsProvider;
import 'package:skystream/common/extensions/sources_request.dart'
    show SourcesPurpose, SourcesRequest;
import 'package:skystream/common/extensions/stremio_play.dart'
    show subtitleLanguageNameProvider;
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/common/l10n/app_locale.dart' show appLocaleProvider;
import 'package:skystream/common/metadata/metadata_providers.dart'
    show tmdbClientProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/sources/source_list.dart';
import 'package:skystream/core/utils/stream_quality_sorter.dart'
    show heightOrderProvider;
import 'package:skystream/features/player/domain/track_language.dart'
    show languageNameOf;
import 'package:skystream/features/title/application/sources_view_controller.dart';
import 'package:skystream/features/title/application/title_download.dart'
    show SavedTogether;
import 'package:skystream/features/title/presentation/sources_panel.dart';
import 'package:skystream/features/title/presentation/sources_saving.dart'
    show PanelDownloads;

import '../../../support/fake_title_downloads.dart';
import '../../../support/search_fakes.dart' show FakeSearchHostChecks;
import '../../developer/support/fakes.dart' show FakeNavigator;
import 'by_hand_support.dart';
import 'sources_view_support.dart';

export 'package:sky_extensions/sky_extensions.dart';

export 'package:skystream/common/downloads/title_downloads.dart';
export 'package:skystream/common/extensions/sources_request.dart'
    show SourcesPurpose;
export 'package:skystream/features/title/application/title_download.dart'
    show SavedTogether;

export '../../../support/fake_title_downloads.dart';
export 'by_hand_support.dart';
export 'sources_view_support.dart';

const pending = StremioQueryOutcome.pending;
const linked = StremioQueryOutcome.links;

/// A page with one button, which opens the panel.
final class PanelPage {
  PanelPage(
    this.tester,
    this.request,
    this.preset, {
    bool nuvio = true,
    this.downloads,
    this.together,
  }) : calls = FakeSourcesCalls(nuvioActive: nuvio, hasTmdbKey: true);

  final WidgetTester tester;
  final SourcesRequest request;
  final FormFactorPreset preset;
  final FakeSourcesCalls calls;
  final probe = FakeLinkProbe();
  final checks = FakeSearchHostChecks();

  /// What saves its links, or null where nothing does.
  final FakeTitleDownloads? downloads;

  /// What else is saved with a link, or null for that one alone.
  final SavedTogether? together;

  /// The downloads it was asked to show, and what closes it, the last one's.
  final there = <DownloadState?>[];
  VoidCallback? close;

  DownloadId get _id => DownloadId.of(request.title.item, request.episode);

  /// How the download of what it lists links for is doing.
  late final _download = StreamProvider<DownloadState?>(
    (ref) =>
        downloads!.watchTitle(request.title.item).map((states) => states[_id]),
  );

  /// Says how that is doing.
  void put(DownloadState? state) => downloads!.put(_id, state);
  final navigator = FakeNavigator();
  final toasts = NfToastController();
  final debrid = FakeDebridService();

  /// What the search by hand asks (`by_hand_support.dart`).
  final tmdb = TmdbNames();

  /// How often debrid's settings were read.
  int debridReads = 0;

  /// What each panel that closed gave.
  final picks = <SourcesPick?>[];

  /// The addresses given to other apps, and whether one takes them.
  final outside = <Uri>[];
  Future<bool> Function() takes = () async => true;

  /// Whether anybody had been asked as its first frame was drawn.
  bool? askedInFirstFrame;

  bool get isTv => preset == FormFactorPreset.tv;

  SourcesViewController get controller =>
      ProviderScope.containerOf(tester.element(find.byType(SourceList)))
          .read(sourcesViewControllerProvider(request).notifier);

  Future<void> _open(BuildContext context) async => picks.add(
    await openSourcesPanel(
      context,
      request,
      downloads: downloads == null
          ? null
          : PanelDownloads(
              downloads: downloads!,
              together: together,
              state: _download.select((it) => it.value),
              item: (_) => request.title.item,
              name: 'Silent Harbor',
              onThere: (_, state, close) {
                there.add(state);
                this.close = close;
              },
            ),
      openOutside: (address) {
        outside.add(address);
        return takes();
      },
    ),
  );

  /// Opens it, by a key ([byKey]) or a finger, and draws the first frame alone.
  Future<void> open({bool? byKey}) async {
    if (byKey ?? isTv) {
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    } else {
      await tester.tap(findStop('opener'));
    }
    tester.binding.addPostFrameCallback(
      (_) => askedInFirstFrame =
          calls.stremioCalls.isNotEmpty || calls.nuvioCalls.isNotEmpty,
    );
    await tester.pump();
  }

  /// An answer lands, and the frame it asks for shows it.
  Future<void> _frame() async {
    await tester.pump();
    await tester.pump();
  }

  /// Lets what came show, and what moves come to rest. Never while a link is
  /// tested: its card turns until the test is answered ([probe]).
  Future<void> settle() async {
    await tester.pump();
    await tester.pumpAndSettle();
  }

  /// Stremio's add-ons say how far they are, and give [links].
  Future<void> addons(
    Map<StremioAddon, StremioQueryOutcome> outcomes, [
    List<StremioStream> links = const [],
    Map<StremioAddon, ExtensionFailure> failures = const {},
  ]) async {
    final waits = outcomes.values.contains(pending);
    final call = calls.stremioCalls.last;
    call.send(
      StremioStreamsProgress(
        statuses: [
          for (final MapEntry(key: addon, value: outcome) in outcomes.entries)
            stremioStatus(addon, outcome, failure: failures[addon]),
        ],
        streams: links,
        ids: const ['tt900000001'],
        isLoading: waits,
      ),
    );
    if (!waits) await call.close();
    await _frame();
  }

  /// Nuvio's scrapers say how far they are, and give [links].
  Future<void> scrapers(
    Map<ExtensionId, NuvioRunOutcome> outcomes, [
    List<NuvioStream> links = const [],
    Map<ExtensionId, ExtensionFailure> failures = const {},
  ]) async {
    final waits =
        outcomes.values.contains(NuvioRunOutcome.running) ||
        outcomes.values.contains(NuvioRunOutcome.pending);
    final call = calls.nuvioCalls.last;
    call.send(
      NuvioStreamsProgress(
        statuses: [
          for (final MapEntry(key: scraper, value: outcome) in outcomes.entries)
            nuvioStatus(scraper, outcome, failure: failures[scraper]),
        ],
        streams: links,
        isLoading: waits,
      ),
    );
    if (!waits) await call.close();
    await _frame();
  }

  /// The words the panel shows.
  bool shows(String text) => find.text(text).evaluate().isNotEmpty;
}

/// Pumps the page on [preset], and opens the panel by a key where the device
/// has one ([byKey]). Nuvio is off unless [nuvio] says so, and debrid unless
/// [debrid] does. [providers] are those who have titles of their own.
Future<PanelPage> openPanel(
  WidgetTester tester, {
  FormFactorPreset preset = FormFactorPreset.tv,
  LoadedTitle? title,
  Episode? episode,
  bool nuvio = false,
  Locale? locale,
  double scale = 1,
  bool reduceMotion = false,
  bool? byKey,
  bool settles = true,
  DebridConfig debrid = debridOff,
  Future<void>? debridRead,
  FakeTitleDownloads? downloads,
  SavedTogether? together,
  SourcesPurpose purpose = SourcesPurpose.play,
  SearchableProviders providers = const SearchableProviders([]),
}) async {
  if (scale != 1) {
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }
  final page = PanelPage(
    tester,
    SourcesRequest(
      title: title ?? tmdbLoaded(),
      episode: episode,
      purpose: purpose,
    ),
    preset,
    nuvio: nuvio,
    downloads: downloads,
    together: together,
  );
  addTearDown(page.toasts.dispose);
  final overrides = [
    sourcesCallsProvider.overrideWithValue(page.calls),
    linkProbeServiceProvider.overrideWithValue(page.probe),
    hostChecksProvider.overrideWithValue(page.checks),
    appNavigatorProvider.overrideWithValue(page.navigator),
    heightOrderProvider.overrideWithValue(() async => null),
    searchableProvidersProvider.overrideWithValue(AsyncData(providers)),
    appLocaleProvider.overrideWithBuild(
      (ref, _) => locale ?? const Locale('en'),
    ),
    debridSettingsProvider.overrideWith(() {
      page.debridReads++;
      return FakeDebridSettings(debrid, read: debridRead);
    }),
    debridServiceProvider.overrideWithValue(page.debrid),
    tmdbClientProvider.overrideWithValue(page.tmdb.client()),
    titleDownloadsProvider.overrideWithValue(downloads),
    subtitleLanguageNameProvider.overrideWithValue(languageNameOf),
  ];
  const widgets = GlobalWidgetsLocalizations.delegate;
  final direction = locale == null || !widgets.isSupported(locale)
      ? TextDirection.ltr
      : (await widgets.load(locale)).textDirection;
  await pumpNf(
    tester,
    Scaffold(
      body: Builder(
        builder: (context) => Align(
          alignment: Alignment.topLeft,
          // A TestStop answers keys alone, so the finger has its own way.
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => page._open(context),
            child: TestStop(
              'opener',
              autofocus: true,
              onActivate: () => page._open(context),
            ),
          ),
        ),
      ),
    ),
    preset: preset,
    locale: locale,
    textDirection: direction,
    reduceMotion: reduceMotion,
    theme: NfTheme.build(device: preset.device),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    around: (navigator) => NfToastHost(
      suppressed: ValueNotifier(false),
      controller: page.toasts,
      child: navigator,
    ),
    above: (app) => ProviderScope(overrides: overrides, child: app),
  );
  await tester.pump();
  await page.open(byKey: byKey);
  if (settles) await page.settle();
  return page;
}

/// Presses [keys], and lets what they start come to rest.
Future<void> keys(WidgetTester tester, String keys) async {
  await press(tester, keys);
  await tester.pumpAndSettle();
}

/// The link of [addon] called [name], as high as [height] says.
StremioStream at(int height, {StremioAddon? by, String? name}) => stremioStream(
  by ?? addonA,
  'https://cdn.test/k3y/${name ?? height}.mkv',
  name: '${height}p',
);

/// What is put on the clipboard from now on.
List<String> watchClipboard(WidgetTester tester) {
  final copied = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
  return copied;
}
