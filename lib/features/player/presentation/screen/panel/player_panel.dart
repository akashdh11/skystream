/// The player's options panel. What it stands on is in `panel_frame.dart`, what
/// its tabs show comes from `panel_tabs.dart`, and what is where and why is plain
/// Dart in `player_panel_model.dart` and `player_panel_metrics.dart`.
///
/// It lies over a film that goes on, so nothing in it fades, nothing casts a
/// blurred shadow, and the picture isn't dimmed: people choose a subtitle's
/// look, or another source, while they look at it.
library;

import 'package:flutter/foundation.dart' show ValueListenable, setEquals;
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show MaterialLocalizations;
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusEngineController,
        FocusEntry,
        FocusGroup,
        FocusGroupKind,
        FocusMemory,
        FormFactor,
        InputModality,
        NfContext,
        NfIconButton,
        NfIcons,
        NfLinedTabs,
        NfMotion,
        NfTab,
        NfTabs,
        NfTabsStyle,
        NfToastRelay,
        NfToasts,
        afterFrameFocus;
import 'package:sky_core/sky_core.dart';

import '../../../../../common/widgets/focus_follow.dart' show stopIdOf;
import '../../../../../common/widgets/held_list.dart' show HeldList;
import '../../../../../common/widgets/scaled_line_height.dart';
import '../../../../../l10n/generated/app_localizations.dart';
import '../../../application/device_subtitle.dart';
import '../../../application/panel_data.dart';
import '../../../application/playback_notifier.dart';
import '../../../application/player_track_actions.dart';
import '../../../application/second_subtitle.dart';
import '../../../domain/side_car_subtitles.dart';
import '../../../domain/torrent_files.dart';
import '../../player_keys.dart';
import '../../player_scope.dart';
import '../../view_models/player_panel_metrics.dart';
import '../../view_models/player_panel_model.dart';
import '../player_fade.dart';
import '../player_look.dart';
import '../tv_look_scale.dart';
import 'panel_frame.dart';
import 'panel_host.dart';
import 'panel_tabs.dart';

export '../../../application/panel_data.dart'
    show
        EpisodeProgress,
        EpisodeProgressLookup,
        PanelData,
        PlayerPanelTab,
        availablePanelTabs;
export 'panel_host.dart';

/// Opens the options panel over the player. It ends as the panel closes.
///
/// The caller keeps the controls up until then: the button that opened it has
/// to be there when the focus comes back.
///
/// It opens on [initialTab], or without one on the tab the person chose last
/// ([memory]). With [focusOnOpen] the row that holds now has the focus, as a
/// remote and a keyboard need it.
///
/// [data] is live. [onOpened] is handed a context in the panel, for the one
/// place that answers Back. On a [weak] TV or computer it doesn't slide. The
/// others are what the tabs work with: see [PanelParts].
///
/// Some keys stay the film's meanwhile ([filmKeysInPanel]). Those are the
/// player's to hear, and the panel leaves them alone.
///
/// With [givesFocusBack] what had the focus has it again once the panel has
/// closed. The player says no: it knows better what is to have it by then.
///
/// What its pages have to say by a toast goes to the toasts that [context] has.
/// The app's are held back while the player is on top.
Future<void> showPlayerPanel(
  BuildContext context, {
  required PlaybackNotifier playback,
  required PlayerTrackActions actions,
  PlayerPanelTab? initialTab,
  required ValueListenable<PanelData> data,
  bool isTv = false,
  DeviceClass? device,
  bool focusOnOpen = false,
  bool weak = false,
  bool givesFocusBack = true,
  ValueChanged<int>? onPickSource,
  ValueChanged<int?>? onPickQuality,
  ValueChanged<Episode>? onPickEpisode,
  ValueChanged<TorrentFile>? onPickFile,
  ValueChanged<BuildContext>? onOpened,
  EpisodeProgressLookup? episodeProgress,
  SideCarSubtitles? sideCars,
  SecondSubtitle? secondSubtitle,
  PickDeviceSubtitle pickSubtitleFile = pickDeviceSubtitle,
  PanelMemory? memory,
  Map<PlayerPanelTab, PanelTabBuilder> tabs = panelTabs,
}) {
  final shape =
      device ?? (isTv ? DeviceClass.tv : FormFactor.of(context).device);
  final parts = PanelParts(
    playback: playback,
    actions: actions,
    data: data,
    onPickSource: onPickSource,
    onPickQuality: onPickQuality,
    onPickEpisode: onPickEpisode,
    onPickFile: onPickFile,
    episodeProgress: episodeProgress,
    sideCars: sideCars,
    secondSubtitle: secondSubtitle,
    pickSubtitleFile: pickSubtitleFile,
    weak: weak,
  );
  // Now, not as the route builds: whoever opened it can be gone by then.
  final toasts = NfToasts.maybeOf(context);
  return Navigator.of(context).push<void>(
    PanelRoute(
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      slides:
          !PlayerFade.holdsStill(shape, weak: weak) &&
          !NfMotion.reduced(context),
      givesFocusBack: givesFocusBack,
      builder: inPlayerScopeOf(context, (routeContext) {
        onOpened?.call(routeContext);
        final panel = TvLookScale(
          device: shape,
          child: PlayerPanel(
            key: PlayerKeys.panel,
            parts: parts,
            device: shape,
            tabs: tabs,
            initialTab: initialTab,
            memory: memory ?? PanelMemory.app,
            focusOnOpen: focusOnOpen,
            onClose: () => Navigator.of(routeContext).pop(),
          ),
        );
        return toasts == null
            ? panel
            : NfToastRelay(toasts: toasts, child: panel);
      }),
    ),
  );
}

/// The panel in its route.
class PlayerPanel extends StatefulWidget {
  const PlayerPanel({
    super.key,
    required this.parts,
    required this.device,
    required this.tabs,
    required this.memory,
    required this.onClose,
    this.initialTab,
    this.focusOnOpen = false,
  });

  final PanelParts parts;
  final DeviceClass device;
  final Map<PlayerPanelTab, PanelTabBuilder> tabs;
  final PanelMemory memory;
  final VoidCallback onClose;
  final PlayerPanelTab? initialTab;
  final bool focusOnOpen;

  // The names of its focus groups and stops. What a tab shows has names of its
  // own (`PanelRows`).

  static const String strip = 'player.panel.tabs';
  static const String closeStop = 'player.panel.close';
  static const String backStop = 'player.panel.back';
  static const String _head = 'player.panel.head';
  static const String _body = 'player.panel.body';
  static const String _pageHead = 'player.panel.page.head';
  static const String _pageBody = 'player.panel.page.body';

  @override
  State<PlayerPanel> createState() => _PlayerPanelState();
}

class _PlayerPanelState extends State<PlayerPanel> implements PanelHost {
  late final PanelTabChoice _choice = PanelTabChoice(
    _data.value.tabs,
    asked: widget.initialTab,
    memory: widget.memory,
  );
  late PlayerPanelTab _shown = _choice.shownOf(_data.value.tabs);
  PanelPage? _page;

  /// What the tab is built from. Under a page nobody sees it, so it hears no
  /// news until the page has gone.
  late final ValueNotifier<PanelData> _seen = ValueNotifier(_data.value);

  /// What the strip has its tabs from.
  late PanelData _stripped = _data.value;

  /// What brings the focus in, as soon as nothing lies over the panel.
  VoidCallback? _entry;
  late FocusEngineController _engine;
  late PanelMetrics _metrics;

  /// They have the focus while something in a tab, or in a page, has it.
  final FocusNode _inTab = FocusNode(debugLabel: PlayerPanel._body);
  final FocusNode _inPage = FocusNode(debugLabel: PlayerPanel._pageBody);

  /// What had the focus as the page opened: its list, else the stop itself.
  String? _fromList;
  String? _fromStop;

  ValueListenable<PanelData> get _data => widget.parts.data;

  @override
  void initState() {
    super.initState();
    _data.addListener(_onData);
    if (widget.focusOnOpen) {
      _comeIn(() => _enter(PlayerPanel._body, _inTab));
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _metrics = PanelMetrics(
      device: widget.device,
      window: MediaQuery.sizeOf(context),
      safeArea: MediaQuery.viewPaddingOf(context),
      keyboard: MediaQuery.viewInsetsOf(context).bottom,
      rtl: Directionality.of(context) == TextDirection.rtl,
    );
    _engine = FocusEngine.of(context);
    // What lay over the panel has gone.
    if (_onTop && _entry != null) _comeIn(_entry!);
  }

  @override
  void dispose() {
    _data.removeListener(_onData);
    _seen.dispose();
    _inTab.dispose();
    _inPage.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------ for the tabs

  @override
  PanelParts get parts => widget.parts;

  @override
  DeviceClass get device => widget.device;

  @override
  EdgeInsets get padding => _metrics.rows;

  @override
  EdgeInsets get chips => _metrics.chips;

  /// Whether it has a × of its own. A remote's Back closes it, and a × would only
  /// be one more stop there. A desktop in "Full screen mode" looks like a TV, and
  /// has a mouse.
  bool get _hasClose =>
      !(device == DeviceClass.tv && FormFactor.of(context).isTv);

  @override
  void close() {
    if (_onTop) widget.onClose();
  }

  @override
  void openPage(PanelPage page) {
    if (_page == null) {
      final at = _inTab.hasFocus ? FocusManager.instance.primaryFocus : null;
      _fromStop = stopIdOf(at);
      _fromList = null;
      at?.context?.visitAncestorElements((element) {
        if (element.widget case HeldList(:final id)) _fromList = id;
        return _fromList == null;
      });
    }
    _swap(
      () => _page = page,
      then: () => _enter(PlayerPanel._pageBody, _inPage),
    );
  }

  @override
  bool Function()? stepBack;

  void _back() {
    if (stepBack?.call() ?? false) return;
    closePage();
  }

  /// Back to the row that opened the page. Its list knows it still, wherever it
  /// is by now, and which one took its place if it has gone.
  @override
  void closePage() {
    if (_page == null) return;
    final route = FocusMemory.routeKeyOf(context);
    _swap(
      () {
        _page = null;
        _seen.value = _data.value;
      },
      then: () {
        final list = _fromList;
        final stop = _fromStop;
        if (list != null || stop == null) {
          return _enter(list ?? PlayerPanel._body, _inTab);
        }
        if (!_engine.focusStop(route, stop)) {
          _enter(PlayerPanel._body, _inTab);
        }
      },
    );
  }

  // --------------------------------------------------------------- the focus

  /// Whether somebody goes by the focus: with a remote or a keyboard, and not
  /// with a finger.
  bool get _steered =>
      widget.focusOnOpen || InputModality.of(context).focusVisible;

  /// Makes [change], which takes away what has the focus, and [then] brings the
  /// focus to where it belongs.
  ///
  /// The focus is let go first. For a stop that goes while it has it, the engine
  /// finds the one beside it, and a list would take that for the row it was on.
  /// What lies over the panel keeps it, and [then] waits until that has gone.
  void _swap(VoidCallback change, {required VoidCallback then}) {
    if (_steered) {
      if (_onTop) FocusManager.instance.primaryFocus?.unfocus();
      _comeIn(then);
    }
    setState(change);
  }

  /// Makes [entry] once the frame is done, or once nothing lies over the panel.
  void _comeIn(VoidCallback entry) {
    _entry = entry;
    afterFrameFocus(() {
      if (!mounted || !_onTop || _entry != entry) return;
      _entry = null;
      entry();
    }, requestFrame: true);
  }

  /// Brings the focus into [group], unless something [there] has taken it by
  /// itself. A group with no stop yet, while a list is read, gets it with its
  /// first one, if no key is pressed before.
  void _enter(String group, FocusNode there) {
    if (!there.hasFocus) _engine.requestEntry(group);
  }

  /// Whether nothing lies over the panel, and it isn't on its way out.
  bool get _onTop => ModalRoute.isCurrentOf(context) ?? true;

  // ---------------------------------------------------------------- the tabs

  void _choose(PlayerPanelTab tab) {
    _choice.choose(tab);
    if (tab != _shown) setState(() => _shown = tab);
  }

  /// If another tab is to show now, the focus stays where it is: in the list,
  /// whose place the other list takes, or on the strip, and there on the open
  /// tab, or a TV would open the one it fell on.
  void _onData() {
    final data = _data.value;
    final shown = _choice.shownOf(data.tabs);
    if (_page == null || shown != _shown) _seen.value = data;
    if (shown == _shown) {
      if (!setEquals(data.tabs, _stripped.tabs)) {
        setState(() => _stripped = data);
      }
      return;
    }
    // The row that opened a page went with its tab.
    _fromList = _fromStop = null;
    void change() {
      _stripped = data;
      _shown = shown;
    }

    final at = stopIdOf(FocusManager.instance.primaryFocus);
    if (_inTab.hasFocus || !_onTop && _page == null) {
      _swap(change, then: () => _enter(PlayerPanel._body, _inTab));
    } else if (at != null && at.startsWith('${PlayerPanel.strip}.')) {
      _swap(change, then: () => _engine.requestEntry(PlayerPanel.strip));
    } else {
      setState(change);
    }
  }

  // --------------------------------------------------------------- the build

  @override
  Widget build(BuildContext context) {
    final page = _page;
    return PopScope<void>(
      canPop: page == null,
      onPopInvokedWithResult: (gone, _) {
        if (!gone) return _back();
        // One that still waits for a list would land in what comes next.
        _entry = null;
        _engine.cancelEntry();
      },
      child: PlayerLook(
        device: device,
        child: FocusGroup(
          // The name the kit's own overlays have.
          id: 'overlay',
          kind: FocusGroupKind.panel,
          entry: FocusEntry.first,
          child: PanelSurface(
            metrics: _metrics,
            label: AppLocalizations.of(context)!.options,
            onClose: close,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Under a page the tab stays as it was left: its place, its row
                // and what it has read.
                Offstage(
                  offstage: page != null,
                  child: TickerMode(
                    enabled: page == null,
                    child: ExcludeFocus(
                      excluding: page != null,
                      child: _tabs(context),
                    ),
                  ),
                ),
                if (page != null)
                  KeyedSubtree(
                    key: ObjectKey(page),
                    child: Builder(
                      builder: (context) => _pageOf(context, page),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _tabs(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final shown = _shown;
    return _Step(
      metrics: _metrics,
      headId: PlayerPanel._head,
      bodyId: PlayerPanel._body,
      bodyNode: _inTab,
      onClose: _hasClose ? close : null,
      start: _metrics.headStart,
      head: Align(
        alignment: AlignmentDirectional.centerStart,
        child: NfTabs(
          id: PlayerPanel.strip,
          style: NfTabsStyle.lined,
          tabs: [
            for (final tab in PanelTab.of(_stripped, l10n))
              NfTab(id: tab.id.name, label: tab.label),
          ],
          selected: shown.name,
          onSelected: (tab) => _choose(PlayerPanelTab.values.byName(tab)),
          // Another tab can stand in for theirs, and that one they choose too.
          onReselected: () => _choose(shown),
          onEnter: () => afterFrameFocus(() {
            // OK and Down can have chosen another tab just now.
            if (mounted) _enter(PlayerPanel._body, _inTab);
          }, requestFrame: true),
          // To the ×.
          leavesAtEnd: _hasClose,
          scrolls: true,
          tightens: true,
          // With large text not all of them fit ahead of the ×.
          fadesInto: context.nf.colors.sheet,
        ),
      ),
      body: KeyedSubtree(
        key: PlayerKeys.panelBody(shown),
        child: ValueListenableBuilder(
          valueListenable: _seen,
          builder: (context, data, _) =>
              widget.tabs[shown]?.call(context, this, data) ??
              const SizedBox.shrink(),
        ),
      ),
    );
  }

  Widget _pageOf(BuildContext context, PanelPage page) {
    final tokens = context.nf;
    final step = _Step(
      metrics: _metrics,
      headId: PlayerPanel._pageHead,
      bodyId: PlayerPanel._pageBody,
      bodyNode: _inPage,
      onClose: _hasClose ? close : null,
      start: _hasClose ? _metrics.buttonSide : _metrics.side,
      // A remote has a Back of its own, so there the line only says where one
      // is.
      head: !_hasClose
          ? _PageName(
              page.title,
              parent: PanelTab.labelOf(_shown, AppLocalizations.of(context)!),
              height: NfLinedTabs.heightOn(device),
            )
          : Row(
              children: [
                NfIconButton(
                  icon: NfIcons.back,
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  onPressed: _back,
                  stopId: PlayerPanel.backStop,
                  order: 0,
                ),
                SizedBox(width: tokens.spacing.s4),
                Expanded(
                  child: Semantics(
                    container: true,
                    header: true,
                    headingLevel: 2,
                    child: Text(
                      page.title,
                      maxLines: linesAt(
                        MediaQuery.textScalerOf(context),
                        tokens.typography,
                        most: 1,
                      ),
                      overflow: TextOverflow.ellipsis,
                      style: tokens.typography.titleM.copyWith(
                        color: tokens.colors.text1,
                      ),
                    ),
                  ),
                ),
              ],
            ),
      body: page.builder(context, this),
    );
    // It takes the tab's place in the same route, so a screen reader is told as
    // it would be told of a new one.
    return Semantics(
      container: true,
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: page.title,
      child: step,
    );
  }
}

/// Where a TV's page is, "Subtitles › Style", in the place of the tabs and in their
/// type.
class _PageName extends StatelessWidget {
  const _PageName(this.title, {required this.parent, required this.height});

  final String title;
  final String parent;
  final double height;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final colors = tokens.colors;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: height),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        heightFactor: 1,
        child: Semantics(
          container: true,
          header: true,
          headingLevel: 2,
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  // Flutter mirrors the arrow in a right-to-left line.
                  text: '$parent › ',
                  style: TextStyle(
                    color: colors.text2,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                TextSpan(text: title),
              ],
            ),
            style: NfLinedTabs.styleOf(tokens)
                .copyWith(color: colors.text1, fontWeight: FontWeight.w600),
          ),
        ),
      ),
    );
  }
}

/// A [head] with the × beside it, and the [body].
class _Step extends StatelessWidget {
  const _Step({
    required this.metrics,
    required this.headId,
    required this.bodyId,
    required this.bodyNode,
    required this.onClose,
    required this.start,
    required this.head,
    required this.body,
  });

  final PanelMetrics metrics;
  final String headId;
  final String bodyId;
  final FocusNode bodyNode;

  /// Null where there is no ×.
  final VoidCallback? onClose;

  /// How far [head] is from the start side.
  final double start;
  final Widget head;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    final onClose = this.onClose;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsetsDirectional.fromSTEB(
            start,
            metrics.headAbove,
            onClose == null ? metrics.side : metrics.buttonSide,
            metrics.headUnder,
          ),
          child: FocusGroup(
            id: headId,
            kind: FocusGroupKind.row,
            // The open tab, wherever over the rows the focus comes from.
            entry: FocusEntry.first,
            child: Row(
              children: [
                Expanded(child: head),
                if (onClose != null) ...[
                  SizedBox(width: metrics.headGap),
                  NfIconButton(
                    icon: NfIcons.close,
                    tooltip: MaterialLocalizations.of(context)
                        .closeButtonTooltip,
                    onPressed: onClose,
                    // With no order it comes last: the strip has none either,
                    // and is there before it.
                    stopId: PlayerPanel.closeStop,
                  ),
                ],
              ],
            ),
          ),
        ),
        Expanded(
          child: FocusGroup(
            id: bodyId,
            kind: FocusGroupKind.list,
            entry: FocusEntry.first,
            child: Focus(
              focusNode: bodyNode,
              canRequestFocus: false,
              skipTraversal: true,
              includeSemantics: false,
              child: body,
            ),
          ),
        ),
      ],
    );
  }
}
