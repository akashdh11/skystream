/// Settings with two panes by itself, without the app round it: what the tests of
/// the panes pump, and how they ask what is on show.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfInteractive;
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/features/settings/presentation/settings_page_view.dart';
import 'package:skystream/features/settings/presentation/settings_panes.dart'
    show settingsRest;
import 'package:skystream/features/settings/presentation/settings_section_list.dart';
import 'package:skystream/features/settings/settings.dart';

import '../../../support/app_golden.dart' show pumpAppScreen;

/// What stands around Settings in the app: the router, which gives it the place
/// it went to, and the shell, which unmounts a tab that isn't on show and keeps
/// its storage.
class PanesHost extends StatefulWidget {
  const PanesHost({super.key, required this.tree, required this.place});

  final SettingsTree tree;
  final SettingsPlace? place;

  @override
  State<PanesHost> createState() => PanesHostState();
}

class PanesHostState extends State<PanesHost> {
  final SettingsNote note = SettingsNote();
  final PageStorageBucket _storage = PageStorageBucket();
  late SettingsPlace? _place = widget.place;
  bool _onShow = true;

  /// The places Settings went to by itself, in order.
  final List<String> went = [];

  /// Goes to [place], as a link does. Null is the tab's own address, where a
  /// second tap on Settings in the pill leads.
  void link(String? place) =>
      setState(() => _place = place == null ? null : placeAt(place));

  /// Puts the tab on show, or another one over it.
  void show({required bool on}) => setState(() => _onShow = on);

  void _go(SettingsPlace place) {
    went.add('$place');
    setState(() => _place = place);
  }

  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PageStorage(
    bucket: _storage,
    child: _onShow
        ? SettingsScreen(
            tree: widget.tree,
            open: _place,
            twoPanes: true,
            onGo: _go,
            note: note,
          )
        : const SizedBox.expand(),
  );
}

SettingsPlace placeAt(String place) => SettingsPlace.tryParse(place)!;

/// Settings at [place] in a window like [preset], under chrome 80 high.
Future<PanesHostState> pumpPanes(
  WidgetTester tester, {
  String? place,
  required SettingsTree tree,
  FormFactorPreset preset = FormFactorPreset.desktop,
  EdgeInsetsDirectional insets = const EdgeInsetsDirectional.only(top: 80),
  Locale? locale,
}) async {
  final host = GlobalKey<PanesHostState>();
  await pumpAppScreen(
    tester,
    ShellInsets(
      insets: insets,
      child: PanesHost(
        key: host,
        tree: tree,
        place: place == null ? null : placeAt(place),
      ),
    ),
    preset: preset,
    locale: locale,
  );
  await tester.pumpAndSettle();
  return host.currentState!;
}

/// The place whose page is beside the list.
String shownPage(WidgetTester tester) =>
    '${tester.widget<SettingsPageView>(find.byType(SettingsPageView)).place}';

/// The name of the section [id] in the list.
Finder sectionName(String id) => find.descendant(
  of: find.byType(SettingsSectionList),
  matching: find.text(id),
);

/// The section [id] in the list, which takes the pointer.
Finder sectionNamed(String id) =>
    find.ancestor(of: sectionName(id), matching: find.byType(NfInteractive));

/// Lets the focus rest where it is until the page of its section shows.
Future<void> restKeys(WidgetTester tester) async {
  await tester.pump(settingsRest);
  await tester.pumpAndSettle();
}

/// Presses Back, and whether Settings used it.
Future<bool> pressBack(WidgetTester tester) async {
  final used = await Navigator.of(tester.element(find.byType(SettingsScreen)))
      .maybePop();
  await tester.pumpAndSettle();
  return used;
}
