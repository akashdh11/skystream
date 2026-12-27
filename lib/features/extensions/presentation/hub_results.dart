import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart' show RevealInsets, afterFrameFocus;
import 'package:skystream/common/widgets/page_place.dart';
import 'package:skystream/features/extensions/application/hub_controller.dart';
import 'package:skystream/features/extensions/application/hub_state.dart';
import 'package:skystream/features/extensions/domain/hub_rows.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/presentation/after_turn.dart';
import 'package:skystream/features/extensions/presentation/hub_card.dart';
import 'package:skystream/features/extensions/presentation/hub_columns.dart';
import 'package:skystream/features/extensions/presentation/hub_list.dart';
import 'package:skystream/features/extensions/presentation/hub_opens.dart';
import 'package:skystream/features/extensions/presentation/hub_tv.dart';

/// The search of a whole hub beside its repositories: the field, and under it
/// what was found in all of it. It stands in the place of what is open there, for
/// as long as the person searches (`ExtensionPages`).
class HubResults extends ConsumerStatefulWidget {
  const HubResults({super.key, required this.hub});

  final HubSystem hub;

  /// The last part of its group's name (`settings-<system>-search`).
  static const String part = HubController.results;

  @override
  ConsumerState<HubResults> createState() => _HubResultsState();
}

class _HubResultsState extends ConsumerState<HubResults>
    with PagePlace<HubResults>, HubTvWalk<HubResults>, HubListPage<HubResults> {
  late final TextEditingController _query = TextEditingController(
    text: typedBefore,
  );

  @override
  TextEditingController get query => _query;

  @override
  HubSystem get hub => widget.hub;

  @override
  String get group => 'settings-${hub.system.name}-${HubResults.part}';

  static const HubRows _none = HubRows();

  /// Nothing until there is something to look for.
  @override
  HubRows rowsIn(HubState state) => state.isResult ? state.rows : _none;

  @override
  String queryIn(HubState state) => state.isResult ? state.query : '';

  @override
  int searchableIn(HubState state) => state.searchable;

  @override
  String get typedBefore => ref.read(hubControllerProvider(hub)).query;

  @override
  void look(String typed) => controller.search(typed);

  @override
  int get searchOrder => 0;

  /// It is there to be typed in, and goes as a whole.
  @override
  bool get asksForSearch => true;

  @override
  bool get canSearch => true;

  @override
  void scrolled({required bool atTop}) => controller.scrolled(atTop: atTop);

  @override
  int columnsFor(double width) => HubColumns.countIn(width);

  @override
  void initState() {
    super.initState();
    controller.opened();
    followRows();
    afterFrameFocus(() {
      if (mounted) toSearch();
    }, requestFrame: true);
  }

  /// Whether it is on the screen: its tickers rest in a tab that isn't shown.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    controller.shows(
      this,
      of: HubResults.part,
      isShown: TickerMode.valuesOf(context).enabled,
    );
  }

  @override
  void dispose() {
    final hub = controller..goes(this);
    afterTurn(() => hub.left(of: HubResults.part));
    _query.dispose();
    super.dispose();
  }

  /// "Add repository" is the header's.
  @override
  Future<void> addRepository(BuildContext context) =>
      HubOpens(context, ref, hub).add();

  @override
  Widget build(BuildContext context) => HubCard(
    child: pageWith((context, width) {
      final column = columnIn(context, width);
      final foundNothing = ref.watch(
        hubControllerProvider(hub)
            .select((state) => rowsIn(state).foundNothing),
      );
      return RevealInsets(
        child: scrollWith([
          pageStart,
          ...listSlivers(context, column, foundNothing: foundNothing),
        ]),
      );
    }),
  );
}
