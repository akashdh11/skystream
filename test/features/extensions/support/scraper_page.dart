// Nuvio's hub on the screen, over a `ScraperStage`, and how a test finds its way
// on it (plan 6G, 6G-2): its rows, their switches, the detail and the page of a
// repository.
import 'dart:async' show unawaited;

import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart' show SafeStartDecision;
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/common/settings/settings.dart'
    show SettingsBodyLink, SettingsBodyPlace;
import 'package:skystream/features/extensions/application/hub_controller.dart';
import 'package:skystream/features/extensions/application/hub_state.dart';
import 'package:skystream/features/extensions/domain/hub_facts.dart'
    show HubTest;
import 'package:skystream/features/extensions/domain/hub_rows.dart'
    show HubRepositoryPage;
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/extensions.dart'
    show ExtensionPages;

import '../domain/support/hub_shelf.dart' show tokenOf;
import 'detail_world.dart' show settle;
import 'hub_pump.dart' show HubUnderHeader, hubStop, pumpHub, statusSays;
import 'scraper_stage.dart';

/// The hub in the least of Settings' frame that it needs, and the page of a
/// repository in its place.
class ScraperPanes extends StatefulWidget {
  const ScraperPanes({super.key, this.page, this.isThere = true});

  final String? page;

  /// Whether the person is there as it starts.
  final bool isThere;

  @override
  State<ScraperPanes> createState() => _ScraperPanesState();
}

class _ScraperPanesState extends State<ScraperPanes> {
  late String? page = widget.page;
  late bool isThere = widget.isThere;
  bool isChosen = true;
  final SettingsBodyLink _link = SettingsBodyLink();

  void stand({required bool there, required bool chosen}) => setState(() {
    isThere = there;
    isChosen = chosen;
  });

  void go(String? to) => setState(() => page = to);

  @override
  Widget build(BuildContext context) {
    if (!isThere) return const SizedBox.expand();
    final page = this.page;
    final group = page == null
        ? ScraperPage.group
        : '${ScraperPage.group}-$page';
    return SettingsBodyPlace(
      chosen: isChosen,
      page: page,
      link: _link,
      choose: () {},
      open: (to) => setState(() => this.page = to),
      close: page == null ? null : () => setState(() => this.page = null),
      child: HubUnderHeader(
        HubSystem.nuvio,
        child: FocusGroup(
          key: ValueKey(group),
          id: group,
          kind: FocusGroupKind.list,
          child: const ExtensionPages(hub: HubSystem.nuvio),
        ),
      ),
    );
  }
}

/// Nuvio's hub, as a test reads and presses it.
final class ScraperPage {
  ScraperPage(this.tester, this.stage);

  static const String group = 'settings-nuvio';
  static const String detail = 'settings-nuvio-detail';

  /// The group of the page of the repository `orbit`.
  static final String orbit = '$group-${tokenOf('orbit')}';

  /// What [open] calls the page of all that is on, and the page's group.
  static const String enabled = HubRepositoryPage.installed;
  static const String onGroup = '$group-$enabled';

  final WidgetTester tester;
  final ScraperStage stage;

  /// The hub, or with [page] that repository's page, or [enabled]; [body] in
  /// place of both.
  Future<void> open({
    bool isOn = true,
    String? page,
    Widget? body,
    FormFactorPreset preset = FormFactorPreset.phonePortrait,
    Size? size,
    double textScale = 1,
    Locale? locale,
    SafeStartDecision decision = SafeStartDecision.normal,
    bool isThere = true,
  }) async {
    await pumpHub(
      tester,
      stage.hub,
      preset: preset,
      size: size,
      textScale: textScale,
      locale: locale,
      decision: decision,
      prefs: {HubSystem.nuvio.switched!.key.name: isOn},
      page:
          body ??
          ScraperPanes(
            page: page == null || page == enabled ? page : tokenOf(page),
            isThere: isThere,
          ),
      more: stage.overrides,
    );
    await settle(tester);
  }

  /// The person goes elsewhere, and the page with them.
  Future<void> leave() => _stand(there: false, chosen: false);

  /// The person comes to the page; not [chosen], they only pass by on the list
  /// of the sections, beside which it is drawn.
  Future<void> come({bool chosen = true}) =>
      _stand(there: true, chosen: chosen);

  Future<void> _stand({required bool there, required bool chosen}) async {
    tester
        .state<_ScraperPanesState>(find.byType(ScraperPanes))
        .stand(there: there, chosen: chosen);
    await settle(tester);
  }

  /// The person goes from the hub to the page [to], as [open] names it, or with
  /// null back to the hub.
  Future<void> go(String? to) async {
    tester
        .state<_ScraperPanesState>(find.byType(ScraperPanes))
        .go(to == null || to == enabled ? to : tokenOf(to));
    await settle(tester);
  }

  /// A test of the scraper [name], which ends with [test].
  Future<void> tries(String name, HubTest test) async {
    unawaited(controller.test(scraperId(name)));
    stage.tests.last.end(test);
    await settle(tester);
  }

  /// The stop of the row [name] on the page of all that is on.
  String onRow(String name, {String repository = 'orbit'}) =>
      '$onGroup.${scraperKey(name, repository: repository)}.open';

  /// The stop of the row of [repository] on the hub.
  String repositoryRow([String repository = 'orbit']) =>
      '$group.${tokenOf(repository)}.open';

  /// The stop of a row under Enabled, among what a search on the hub found.
  String row(String name, {String repository = 'orbit'}) =>
      '$group.${scraperKey(name, repository: repository)}.open';

  /// The stop of a row on the page of `orbit`.
  String own(String name) => '$orbit.${scraperListedKey(name)}.open';

  /// The button of the row [stop], before its switch.
  String control(String stop) => '$stop.control';

  String toggle(String stop) => '$stop.toggle';

  /// The switch that the row [stop] ends in.
  NfSwitch switchOf(String stop) => tester.widget<NfSwitch>(
    find.descendant(
      of: find.byKey(ValueKey('$stop.switch')),
      matching: find.byType(NfSwitch),
    ),
  );

  bool isOn(String stop) => switchOf(stop).value;

  /// What the part [name] of the row [stop] says, without its glyph; empty for a
  /// part it hasn't.
  String part(String stop, String name) => tester
      .widgetList<RichText>(
        find.descendant(
          of: find.byKey(ValueKey('$stop.$name')),
          matching: find.byType(RichText),
        ),
      )
      .map((text) => text.text.toPlainText().replaceAll(_glyphs, '').trim())
      .where((text) => text.isNotEmpty)
      .join(' ');

  /// Where an icon font has its glyphs.
  static final RegExp _glyphs = RegExp(
    '[\u{E000}-\u{F8FF}\u{F0000}-\u{10FFFF}]',
    unicode: true,
  );

  String get status => statusSays(tester, group: group);

  /// The person has the hub check its lists.
  Future<void> check() async {
    unawaited(controller.check());
    await settle(tester);
  }

  Future<void> tap(String stop) async {
    final what = hubStop(stop);
    await tester.ensureVisible(what);
    await tester.pump();
    await tester.tap(what);
    await settle(tester);
  }

  /// Opens the detail of the row [stop].
  Future<void> openDetail(String stop) => tap(stop);

  /// Every text on the screen.
  String get says => tester
      .widgetList<RichText>(find.byType(RichText))
      .map((text) => text.text.toPlainText())
      .join('\n');

  ProviderContainer get container =>
      ProviderScope.containerOf(tester.element(find.byType(ScraperPanes)));

  HubState get state => container.read(hubControllerProvider(HubSystem.nuvio));

  HubController get controller =>
      container.read(hubControllerProvider(HubSystem.nuvio).notifier);

  /// Ends each pass that was asked for, and those that follow.
  Future<void> endPasses() async {
    for (var ended = 0; ended < stage.hub.passes.length; ended++) {
      stage.hub.passes[ended].end();
      await settle(tester);
    }
  }
}
