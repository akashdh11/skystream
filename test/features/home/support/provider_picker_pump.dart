// What the provider picker's tests open it with and read of it (plan 3E, Task
// 3E-4; plan 3I, Task 3I-4): a page of their own, a view given on a stream,
// entries, and finders for its parts.
//
// Every package, provider and plugin is made up.
import 'dart:async' show StreamController, unawaited;

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfButton, NfChip, NfMenuRow;
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart' show Preferences;
import 'package:sky_test/sky_test.dart' show FormFactorPreset, findStop;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/extensions/provider_kinds.dart';
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableState;
import 'package:skystream/common/home/home_choice.dart';
import 'package:skystream/common/home/home_providers.dart';
import 'package:skystream/features/home/application/home_view_state.dart';
import 'package:skystream/features/home/presentation/provider_picker.dart';

import '../../../support/app_golden.dart';
import 'home_screen_fakes.dart' show readyEntry;

/// The Home-providers view as a case gives it: a broadcast stream, so that
/// each page a case pumps listens to it afresh, and a view given while the
/// picker is open reaches it, as the real view's changes do.
final class PickerViews {
  PickerViews() {
    // Not awaited (Ruling 2J-50, C3), as Search's tests close their views.
    addTearDown(() => unawaited(_out.close()));
  }

  final _out = StreamController<HomeProviders>.broadcast();

  /// The override that gives the view from this stream.
  Override get override =>
      homeProvidersProvider.overrideWith((ref) => _out.stream);

  /// Gives a view listing [providers], and draws what it changes.
  Future<void> give(WidgetTester tester, List<HomeProvider> providers) async {
    _out.add(HomeProviders(providers));
    await tester.pump();
    await tester.pump();
  }
}

/// What a case's page holds: the choice it opens the picker with, and each
/// answer of the pickers it opened, in order.
final class PickerHost {
  PickerHost(this.choice);

  final HomeChoiceState choice;

  final answers = <ProviderPick?>[];

  Future<void> open(BuildContext context) async {
    answers.add(await showProviderPicker(context, choice: choice));
  }
}

/// The page a case opens the picker from: it watches the view, as Home's
/// controller listens to it, so the view has its value when the picker opens;
/// its one control, Open, the stop `opener`, focused as it builds, opens it.
class PickerHostPage extends ConsumerWidget {
  const PickerHostPage(this.host, {super.key});

  final PickerHost host;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(homeProvidersProvider);
    return Center(
      child: NfButton(
        label: 'Open',
        stopId: 'opener',
        autofocus: true,
        onPressed: () => unawaited(host.open(context)),
      ),
    );
  }
}

/// Pumps the page a case opens the picker from, laid out like [preset], over
/// a view listing [providers] ([views], or a stream of its own), or with no
/// value yet when [providers] is null, as at a cold start; with [overrides], and
/// over [preferences], which nothing can read without them;
/// then opens the picker with [choice], as Enter on Open does, unless [open]
/// is false.
Future<PickerHost> pumpPicker(
  WidgetTester tester, {
  required List<HomeProvider>? providers,
  PickerViews? views,
  HomeChoiceState choice = const HomeUnchosen(),
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Locale? locale,
  bool reduceMotion = false,
  List<Override> overrides = const [],
  Preferences? preferences,
  bool open = true,
}) async {
  final host = PickerHost(choice);
  final source = views ?? PickerViews();
  await pumpAppScreen(
    tester,
    PickerHostPage(host),
    preset: preset,
    locale: locale,
    reduceMotion: reduceMotion,
    overrides: [
      source.override,
      if (preferences != null)
        preferencesProvider.overrideWithValue(preferences),
      ...overrides,
    ],
  );
  if (providers != null) await source.give(tester, providers);
  if (open) await openPicker(tester);
  return host;
}

/// Opens the picker as Enter on the page's Open does, and lets it settle.
Future<void> openPicker(WidgetTester tester) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await tester.pumpAndSettle();
}

/// The picker's rows that are built, top down.
List<NfMenuRow> pickerRows(WidgetTester tester) =>
    tester.widgetList<NfMenuRow>(find.byType(NfMenuRow)).toList();

/// The picker's row whose stop is [stop]: on screen, or, with [skipOffstage]
/// false, built in the list's cache too.
Finder pickerRow(String stop, {bool skipOffstage = true}) =>
    find.byWidgetPredicate(
      (widget) => widget is NfMenuRow && widget.stopId == stop,
      description: 'the picker row "$stop"',
      skipOffstage: skipOffstage,
    );

/// The picker's row whose stop is [stop], as built.
NfMenuRow pickerRowOf(WidgetTester tester, String stop) =>
    tester.widget<NfMenuRow>(pickerRow(stop));

/// The picker's list.
Finder get pickerList => find.byType(CustomScrollView);

/// How far the picker's list is scrolled.
double pickerOffsetOf(WidgetTester tester) => tester
    .state<ScrollableState>(
      find.descendant(of: pickerList, matching: find.byType(Scrollable)).first,
    )
    .position
    .pixels;

/// The picker's search field's text.
Finder get pickerField => find.descendant(
  of: findStop('home-picker-search'),
  matching: find.byType(EditableText),
);

/// A SkyStream plugin's base provider called [name], ready, from [repository].
HomeProvider pickerBase(String name, {String? repository}) =>
    pickerOfKinds(readyEntry(name), kUndeclaredKinds, repository: repository);

/// The SkyStream plugin [name]'s one entry for the whole of it, at [state]:
/// still loading (pending), or failed to load.
HomeProvider pickerPlugin(
  String name,
  SearchableState state, {
  Set<ProviderKind> kinds = kUndeclaredKinds,
}) {
  final package = 'dev.skystream.picker.${name.toLowerCase()}';
  return HomeProvider(
    id: 'skystream:$package',
    plugin: ExtensionId(ExtensionSystem.skystream, package),
    name: name,
    state: state,
    kinds: kinds,
  );
}

/// The CloudStream plugin [name]'s one entry for the whole of it, at
/// [state]: its providers not known yet.
HomeProvider pickerCsPlugin(String name, SearchableState state) {
  final id = 'f6e5d4c3b2/${name.replaceAll(' ', '')}';
  return HomeProvider(
    id: 'cloudstream:$id',
    plugin: ExtensionId(ExtensionSystem.cloudstream, id),
    name: name,
    state: state,
  );
}

/// A CloudStream provider called [name], ready, of [kinds], in the plugin
/// [plugin], which is null where the two have one name.
HomeProvider pickerCs(
  String name, {
  String? plugin,
  Set<ProviderKind> kinds = kUndeclaredKinds,
}) {
  final id = 'f6e5d4c3b2/${(plugin ?? name).replaceAll(' ', '')}';
  return HomeProvider(
    id: 'cs3:$id/$name',
    plugin: ExtensionId(ExtensionSystem.cloudstream, id),
    provider: name,
    name: name,
    pluginName: plugin,
    registration: '1',
    state: SearchableState.ready,
    kinds: kinds,
  );
}

/// [entry], of [kinds], from [repository] where it is given.
HomeProvider pickerOfKinds(
  HomeProvider entry,
  Set<ProviderKind> kinds, {
  String? repository,
}) => HomeProvider(
  id: entry.id,
  plugin: entry.plugin,
  provider: entry.provider,
  name: entry.name,
  pluginName: entry.pluginName,
  repositoryName: repository ?? entry.repositoryName,
  registration: entry.registration,
  state: entry.state,
  kinds: kinds,
);

/// The picker's chips, in their order.
List<NfChip> pickerChips(WidgetTester tester) => tester
    .widgetList<NfChip>(find.byType(NfChip, skipOffstage: false))
    .toList();

/// What the picker's selected chips say.
List<String> pickerChosen(WidgetTester tester) => [
  for (final chip in pickerChips(tester))
    if (chip.selected) chip.label,
];
