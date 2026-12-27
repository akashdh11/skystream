import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/services.dart'
    show
        HardwareKeyboard,
        KeyDownEvent,
        KeyEvent,
        LogicalKeyboardKey,
        TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEngine,
        FocusGroup,
        FocusGroupKind,
        NfContext,
        NfFieldButton,
        NfMenuRow,
        NfTextField,
        OverlayIntent,
        showNfAdaptive;
import 'package:skystream/common/l10n/app_texts.dart' show englishTexts;
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/features/settings/presentation/settings_scope_of.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Opens the search over [tree] (plan 6F, Ruling 6F-R20), and completes with
/// what is picked there, or with null when it is left.
///
/// It is a sheet on a phone and a dialog elsewhere, over the page, so the list
/// and the page beside it stay as they are while somebody types.
Future<SettingsHit?> showSettingsSearch(
  BuildContext context,
  SettingsTree tree,
) => showNfAdaptive<SettingsHit>(
  context,
  intent: OverlayIntent.browseSurface,
  title: AppLocalizations.of(context)!.settingsSearch,
  scrollable: false,
  builder: (_) => _Search(tree: tree),
);

/// The way to the search, over the list of the sections on phones, tablets and
/// desktops.
///
/// It looks like a search field and is a button, as the bar over Android's own
/// settings is.
class SettingsSearchButton extends StatelessWidget {
  /// A button that calls [onPressed].
  const SettingsSearchButton({super.key, required this.onPressed, this.order});

  /// Opens the search.
  final VoidCallback onPressed;

  /// Its place among the stops round it.
  final int? order;

  /// Its stop.
  static const String stopId = 'settings-search';

  @override
  Widget build(BuildContext context) => NfFieldButton(
    // One word has room at twice the text size too. What is searched stands
    // over it, and a screen reader hears it.
    hint: AppLocalizations.of(context)!.search,
    semanticLabel: AppLocalizations.of(context)!.settingsSearch,
    onPressed: onPressed,
    stopId: stopId,
    order: order,
  );
}

/// Calls [onPressed] at Ctrl+F, and at Cmd+F on Apple's systems, while the page
/// it stands on is on show and nothing lies over it.
///
/// It is round the whole of Settings and not at the button, which a long list
/// drops as it scrolls away.
class SettingsSearchKey extends StatefulWidget {
  /// Hears the key for [child].
  const SettingsSearchKey({
    super.key,
    required this.onPressed,
    required this.child,
  });

  /// Opens the search.
  final VoidCallback onPressed;

  /// Settings.
  final Widget child;

  @override
  State<SettingsSearchKey> createState() => _SettingsSearchKeyState();
}

class _SettingsSearchKeyState extends State<SettingsSearchKey> {
  /// Ctrl+F, and Cmd+F on Apple's systems.
  static SingleActivator get _find {
    final apple = switch (defaultTargetPlatform) {
      TargetPlatform.macOS || TargetPlatform.iOS => true,
      _ => false,
    };
    return SingleActivator(
      LogicalKeyboardKey.keyF,
      control: !apple,
      meta: apple,
      includeRepeats: false,
    );
  }

  ModalRoute<Object?>? _route;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  /// Hears the keys before the focus tree, since the focus may be nowhere.
  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent ||
        !_find.accepts(event, HardwareKeyboard.instance) ||
        !FocusEngine.of(context).isShown(_route)) {
      return false;
    }
    widget.onPressed();
    return true;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The search: its field, and what it finds under it.
///
/// Nothing is read before the first letter. What there is to find is put
/// together then, once ([SettingsSearch]).
///
/// The field stands still over the list. With little room, as on a phone on its
/// side with the keyboard up, it scrolls along with it: what is left for the
/// list would be less than a row.
class _Search extends ConsumerStatefulWidget {
  const _Search({required this.tree});

  final SettingsTree tree;

  @override
  ConsumerState<_Search> createState() => _SearchState();
}

class _SearchState extends ConsumerState<_Search> {
  /// The group of what is found. Its stops are `settings-found.<n>`.
  static const String _group = 'settings-found';

  /// The field, which keeps the focus and the keyboard as it changes its place.
  final GlobalKey _field = GlobalKey(debugLabel: 'the search over Settings');

  final TextEditingController _query = TextEditingController();
  final ScrollController _scroll = ScrollController();
  SettingsSearch? _search;
  List<SettingsHit> _found = const [];
  bool _done = false;

  @override
  void dispose() {
    _query.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _changed(String query) {
    if (query.trim().isNotEmpty) {
      _search ??= SettingsSearch(
        widget.tree,
        settingsScopeOf(context, ref.read),
        l10n: AppLocalizations.of(context)!,
        english: englishTexts,
      );
    }
    setState(() => _found = _search?.find(query) ?? const []);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  /// Closes the search with [hit], once: a second press in the same frame would
  /// close what lies under it.
  void _pick(SettingsHit hit) {
    if (_done || ModalRoute.isCurrentOf(context) != true) return;
    _done = true;
    Navigator.of(context).pop(hit);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final query = _query.text.trim();
    final field = KeyedSubtree(
      key: _field,
      child: NfTextField(
        controller: _query,
        hint: l10n.settingsSearch,
        search: true,
        autofocus: true,
        clearLabel: l10n.searchClearQuery,
        textInputAction: TextInputAction.search,
        stopId: 'settings-find.field',
        order: -1,
        onChanged: _changed,
        // Enter takes the first, as in a desktop's own settings. On a phone the
        // key only puts the keyboard away.
        onSubmitted: tokens.device == DeviceClass.desktop
            ? (_) {
                if (_found.firstOrNull case final first?) _pick(first);
              }
            : null,
      ),
    );
    return LayoutBuilder(
      builder: (context, room) {
        final low =
            room.maxHeight < 4 * NfMenuRow.heightOf(context, caption: true);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!low) field,
            Flexible(
              child: FocusGroup(
                id: _group,
                kind: FocusGroupKind.list,
                child: CustomScrollView(
                  controller: _scroll,
                  shrinkWrap: true,
                  slivers: [
                    if (low) SliverToBoxAdapter(child: field),
                    if (query.isNotEmpty) ...[
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.only(top: tokens.spacing.s8),
                          child: _count(l10n, query),
                        ),
                      ),
                      SliverList.builder(
                        itemCount: _found.length,
                        itemBuilder: _hit,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// Says how much there is, to a screen reader alone while there is something
  /// (WCAG 4.1.3).
  Widget _count(AppLocalizations l10n, String query) {
    final tokens = context.nf;
    return Semantics(
      container: true,
      liveRegion: true,
      label: _found.isEmpty
          ? l10n.searchNoResultsFor(query)
          : l10n.searchSectionResults(_found.length),
      excludeSemantics: true,
      child: _found.isEmpty
          ? Padding(
              padding: EdgeInsets.symmetric(
                horizontal: NfMenuRow.insetOf(context),
                vertical: tokens.spacing.s8,
              ),
              child: Text(
                l10n.searchNoResultsFor(query),
                style: tokens.typography.body.copyWith(
                  color: tokens.colors.text2,
                ),
              ),
            )
          : const SizedBox(height: 1),
    );
  }

  Widget _hit(BuildContext context, int index) {
    final hit = _found[index];
    return NfMenuRow(
      key: ValueKey<(String, String?)>(('${hit.place}', hit.row)),
      label: hit.title,
      caption: hit.path.isEmpty ? null : hit.path.join(' › '),
      captionLines: null,
      icon: hit.icon,
      stopId: '$_group.$index',
      order: index,
      onPressed: () => _pick(hit),
    );
  }
}
