// Puts a hub on the screen, SkyStream's unless a test says another, as Settings
// shows it, over a `HubStage` (plan 6C-6), and reads it by its stops, in any
// language.
import 'dart:io' show File, Platform;
import 'dart:ui' as ui show ImageByteFormat;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ConsumerWidget, ProviderScope, WidgetRef;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart'
    show
        AppDestination,
        AppNavigator,
        DeviceFacts,
        SafeStartDecision,
        SettingsPage;
import 'package:sky_test/sky_test.dart' show FormFactorPreset, pumpNf;
import 'package:skystream/common/l10n/app_field_prompt.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/settings/settings.dart'
    show SettingsBodyLink, SettingsBodyPlace;
import 'package:skystream/features/extensions/application/hub_controller.dart';
import 'package:skystream/features/extensions/domain/hub_status.dart'
    show HubChecking, HubUpdating;
import 'package:skystream/features/extensions/extensions.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../../app/support/test_preferences.dart';
import '../../../support/settings_frame.dart';
import 'hub_fakes.dart';

/// The hub's group, and what every stop on it starts with.
const String hubGroup = 'settings-skystream';

/// The group of the page of all that is installed.
const String installedGroup = '$hubGroup-installed';

/// The stop of "All installed", the hub's row that opens that page.
const String installedRow = '$hubGroup.installed.open';

/// The page of all that is installed, in Settings' frame as [pumpHub] has the
/// hub's.
Widget installedPage() =>
    settingsPageAt('${HubSystem.skystream.system.name}/installed');

/// The stop of the row with the key [key], on the page of [group].
String rowStop(String key, {String group = hubGroup}) => '$group.$key.open';

/// Where Settings was asked to go.
final class HubNavigator extends Fake implements AppNavigator {
  final List<SettingsPage> opened = [];

  /// The tabs whose first page it was asked for.
  final List<AppDestination> tabs = [];

  @override
  void openSettings(SettingsPage page) => opened.add(page);

  @override
  void openTab(AppDestination d) => tabs.add(d);
}

/// Pumps the hub over [stage] in Settings' frame: a page of its own, or on a TV
/// the pane beside the list. [bare] leaves the frame out, and then [chosen]
/// says whether the hub is the place or only looked at. [page] stands in the
/// hub's place, and [more] are overrides beside the stage's. [size] is a window of
/// the test's own, in dp, and [textScale] the person's text size.
Future<HubNavigator> pumpHub(
  WidgetTester tester,
  HubStage stage, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Size? size,
  double textScale = 1,
  Locale? locale,
  SafeStartDecision decision = SafeStartDecision.normal,
  Map<String, Object> prefs = const {},
  bool bare = false,
  bool chosen = true,
  Widget? page,
  List<Override> more = const [],
}) async {
  const widgets = GlobalWidgetsLocalizations.delegate;
  final direction = locale == null || !widgets.isSupported(locale)
      ? TextDirection.ltr
      : (await widgets.load(locale)).textDirection;
  final navigator = HubNavigator();
  final overrides = [
    ...stage.overrides(
      await testPreferences(prefs),
      decision: decision,
      facts: DeviceFacts(
        isTv: preset.isTv,
        isDesktopOs: preset.isDesktopOs,
        osLowRamFlag: false,
        is32BitUserland: false,
        totalRamMb: 4000,
      ),
    ),
    appNavigatorProvider.overrideWithValue(navigator),
    ...more,
  ];
  if (textScale != 1) {
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }
  await pumpNf(
    tester,
    Scaffold(
      body:
          page ??
          (bare
              ? HubFrame(chosen: chosen)
              : settingsPageAt(HubSystem.skystream.system.name)),
    ),
    preset: preset,
    locale: locale,
    textDirection: direction,
    theme: NfTheme.build(device: preset.device),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    above: (app) => RepaintBoundary(
      key: _picture,
      child: ProviderScope(
        overrides: overrides,
        retry: (_, _) => null,
        child: app,
      ),
    ),
    around: (navigator) => NfToastHost(
      suppressed: const AlwaysStoppedAnimation<bool>(false),
      child: AppFieldPrompt(child: navigator),
    ),
  );
  if (size != null) {
    tester.view.physicalSize = size * tester.view.devicePixelRatio;
    await tester.pump();
  }
  // The shelf tells what is on it a moment after the page has come.
  await tester.pump();
  await tester.pump();
  return navigator;
}

/// The hub in the least of Settings' frame that it needs: its group and its
/// place, which a test can change ([HubFrameState.choose]), and the pages it
/// [HubFrameState.opened].
class HubFrame extends StatefulWidget {
  const HubFrame({super.key, this.chosen = true});

  final bool chosen;

  @override
  State<HubFrame> createState() => HubFrameState();
}

class HubFrameState extends State<HubFrame> {
  late bool _chosen = widget.chosen;

  /// The rows whose pages were opened, by their keys.
  final List<String> opened = [];

  void choose() => setState(() => _chosen = true);

  final SettingsBodyLink _link = SettingsBodyLink();

  @override
  Widget build(BuildContext context) => SettingsBodyPlace(
    chosen: _chosen,
    link: _link,
    choose: choose,
    open: opened.add,
    child: const HubUnderHeader(
      HubSystem.skystream,
      child: FocusGroup(
        id: hubGroup,
        kind: FocusGroupKind.list,
        child: ExtensionPages(hub: HubSystem.skystream),
      ),
    ),
  );
}

/// [child], a page of [hub], under the header that Settings draws over it: what
/// the page puts there ([hubHead]). A TV has none.
class HubUnderHeader extends ConsumerWidget {
  const HubUnderHeader(this.hub, {super.key, required this.child});

  final HubSystem hub;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (FormFactor.of(context).isTv) return child;
    final head = hubHead(context, ref, hub);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NfPageHeader(
          title: '',
          titleEnd: head.beside,
          subtitle: head.line,
          end: head.end,
        ),
        Expanded(child: child),
      ],
    );
  }
}

/// Types [text] into the search of the page of [group]. Off a TV it is opened
/// from the header first, when it isn't there yet.
Future<void> typeInSearch(
  WidgetTester tester,
  String text, {
  String group = hubGroup,
}) async {
  if (find.byType(EditableText).evaluate().isEmpty) {
    await tester.tap(hubStop('$group.find'));
    await tester.pump();
    await tester.pump();
  }
  await tester.enterText(find.byType(EditableText), text);
}

/// The hub in the least of Settings' frame that it needs, and the page of a
/// repository in its place, of any system.
class HubPanes extends StatefulWidget {
  const HubPanes(this.hub, {super.key, this.page});

  final HubSystem hub;
  final String? page;

  @override
  State<HubPanes> createState() => HubPanesState();
}

class HubPanesState extends State<HubPanes> {
  late String? page = widget.page;
  final SettingsBodyLink _link = SettingsBodyLink();
  bool _hasLeft = false;
  int _turns = 0;

  /// The window turns: the same page is built anew.
  void turn() => setState(() => _turns++);

  /// The person goes to another page of the app, which stands in this one's
  /// place.
  void leave() => setState(() => _hasLeft = true);

  /// They come back to it.
  void comeBack() => setState(() => _hasLeft = false);

  /// The person opens the hub's page [to], or goes back to the hub for null.
  void show(String? to) => setState(() => page = to);

  @override
  Widget build(BuildContext context) {
    if (_hasLeft) return const SizedBox.shrink();
    final page = this.page;
    final own = 'settings-${widget.hub.system.name}';
    final group = page == null ? own : '$own-$page';
    return SettingsBodyPlace(
      chosen: true,
      page: page,
      link: _link,
      choose: () {},
      open: (to) => setState(() => this.page = to),
      close: page == null ? null : () => setState(() => this.page = null),
      child: HubUnderHeader(
        widget.hub,
        child: FocusGroup(
          key: ValueKey((group, _turns)),
          id: group,
          kind: FocusGroupKind.list,
          child: ExtensionPages(hub: widget.hub),
        ),
      ),
    );
  }
}

/// What the page on the screen, a [page], tells, and asks.
HubController hubControllerOf(
  WidgetTester tester, {
  Type page = ExtensionHubPage,
}) =>
    ProviderScope.containerOf(tester.element(find.byType(page)))
        .read(hubControllerProvider(HubSystem.skystream).notifier);

/// The stop [id].
Finder hubStop(String id) =>
    find.byWidgetPredicate((widget) => widget is FocusStop && widget.id == id);

/// Ends the passes the page has asked for by itself, the read of its lists and
/// then its check, so that it says how its extensions stand.
Future<void> endPasses(WidgetTester tester, HubStage stage) async {
  for (var ended = 0; ended < stage.passes.length;) {
    for (; ended < stage.passes.length; ended++) {
      stage.passes[ended].end();
    }
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }
  final status = ProviderScope.containerOf(
    tester.element(find.byType(ExtensionHubPage)),
  ).read(hubControllerProvider(HubSystem.skystream)).status;
  expect(status, isNot(anyOf(isA<HubChecking>(), isA<HubUpdating>())));
}

/// Puts the focus on the stop [id] of the page, a [page], as the keys would.
Future<void> focusOn(
  WidgetTester tester,
  String id, {
  Type page = ExtensionHubPage,
}) async {
  final at = tester.element(find.byType(page));
  final key = FocusMemory.routeKeyOf(at);
  // As with a person at the keys: it shows.
  InputModalityScope.revealFocus(at);
  expect(FocusEngine.of(at).focusStop(key, id), isTrue, reason: id);
  await tester.pump();
}

/// The part [name] of the row with the key [key]: `name`, `line`, `note`,
/// `count`, `fill`.
Finder rowPart(String key, String name, {String group = hubGroup}) =>
    find.byKey(ValueKey<String>('${rowStop(key, group: group)}.$name'));

/// What [part] says, each text in it.
String textOf(WidgetTester tester, Finder part) => tester
    .widgetList<RichText>(
      find.descendant(of: part, matching: find.byType(RichText)),
    )
    .map((text) => text.text.toPlainText())
    .where((text) => text.trim().isNotEmpty)
    .join(' ');

/// What the row with the key [key] says, as `name | line | note | count`, each
/// part it has.
String rowSays(WidgetTester tester, String key, {String group = hubGroup}) => [
  for (final part in ['name', 'line', 'note', 'count'])
    if (rowPart(key, part, group: group) case final found
        when found.evaluate().isNotEmpty)
      textOf(tester, found),
].where((text) => text.isNotEmpty).join(' | ');

/// What the status line says, on one line or on two: on the page in a narrow window
/// and on a TV, and else in the header.
String statusSays(WidgetTester tester, {String group = hubGroup}) {
  final line = find.byKey(ValueKey('$group.check.status'));
  final header = find.byType(NfPageHeader);
  final said = line.evaluate().isNotEmpty
      ? tester.widget<Text>(line).textSpan!.toPlainText()
      : header.evaluate().isEmpty
      ? ''
      : tester.widget<NfPageHeader>(header).subtitle ?? '';
  return said.replaceAll('\u{A0}', ' ').replaceAll('\n', ' · ').trim();
}

/// What the header's search is called, which says how many it looks through.
String? findSays(WidgetTester tester, {String group = hubGroup}) => tester
    .widget<NfIconButton>(
      find.byWidgetPredicate(
        (widget) => widget is NfIconButton && widget.stopId == '$group.find',
      ),
    )
    .tooltip;

final GlobalKey _picture = GlobalKey();

/// Writes what is on the screen as [name] into the folder that `HUB_PICTURES`
/// names in the environment, to be looked at beside the board; without one it
/// does nothing. It is no golden.
Future<void> takePicture(WidgetTester tester, String name) async {
  final folder = Platform.environment['HUB_PICTURES'];
  if (folder == null) return;
  final boundary =
      _picture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(
      pixelRatio: tester.view.devicePixelRatio,
    );
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$folder/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    image.dispose();
  });
}
