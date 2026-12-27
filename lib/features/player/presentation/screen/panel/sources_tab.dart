import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart' show NfContext;

import '../../../../../common/net/net_providers.dart' show clearanceProvider;
import '../../../../../common/sources/source_filter_strip.dart'
    show SourceFilterStrip;
import '../../../../../common/sources/source_row.dart'
    show SourceRow, SourceSection, SourceTier;
import '../../../../../common/sources/source_rows_view.dart'
    show SourceRowsView;
import '../../../../../l10n/generated/app_localizations.dart';
import '../../../application/panel_data.dart';
import '../../../application/playback_notifier.dart';
import '../../view_models/player_sources.dart';
import 'panel_host.dart';
import 'panel_row_tile.dart' show PanelRowLook, PanelWords;
import 'strip_over_rows.dart';

/// The Sources tab: every link there is, under the qualities they can be
/// narrowed to.
Widget sourcesTab(BuildContext context, PanelHost panel, PanelData data) =>
    _SourcesTab(panel: panel, data: data);

class _SourcesTab extends ConsumerStatefulWidget {
  const _SourcesTab({required this.panel, required this.data});

  final PanelHost panel;
  final PanelData data;

  @override
  ConsumerState<_SourcesTab> createState() => _SourcesTabState();
}

class _SourcesTabState extends ConsumerState<_SourcesTab> {
  /// The quality whose chip is on, also while it has no link.
  SourceTier? _wanted;

  late final PlaybackNotifier _playback = widget.panel.parts.playback;

  /// Whether the link that plays is decoded by the processor, and the moment of
  /// the film that this was asked at last.
  bool _inSoftware = false;
  (int, bool, int)? _askedAt;

  @override
  void initState() {
    super.initState();
    _playback.addListener(_ask);
    _ask();
  }

  @override
  void didUpdateWidget(_SourcesTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    _ask();
  }

  @override
  void dispose() {
    _playback.removeListener(_ask);
    super.dispose();
  }

  /// Asks the engine who decodes: once for each link, again as its picture comes
  /// and as its tracks change, which is when a decoder is made.
  void _ask() {
    final value = _playback.value;
    final now = (
      widget.data.currentSourceIndex,
      value.pictured,
      value.trackRevision,
    );
    if (now == _askedAt) return;
    // Said of another link it would be wrong, and it is built anew by then.
    if (now.$1 != _askedAt?.$1) _inSoftware = false;
    _askedAt = now;
    if (value.pictured && _playback.capabilities.stats) {
      unawaited(_read(now));
    }
  }

  Future<void> _read((int, bool, int) asked) async {
    bool inSoftware;
    try {
      inSoftware = (await _playback.engine.stats()).hardwareVideo == false;
    } on Object {
      // A note less.
      return;
    }
    if (!mounted || asked != _askedAt || inSoftware == _inSoftware) return;
    setState(() => _inSoftware = inSoftware);
  }

  /// Whether the link that plays is on a site that has let the app in.
  bool get _passedCheck {
    final PanelData(:sources, currentSourceIndex: at) = widget.data;
    if (at < 0 || at >= sources.length) return false;
    final address = Uri.tryParse(sources[at].url);
    return address != null &&
        ref.read(clearanceProvider).forUri(address) != null;
  }

  /// Closes first: the pick takes the picture away, and people want to see
  /// whether the new one plays.
  void _pick(SourceRow row) {
    final panel = widget.panel..close();
    panel.parts.onPickSource?.call(row.id);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final _SourcesTab(:panel, :data) = widget;
    final shown = PlayerSources.of(
      data,
      wanted: _wanted,
      playing: PlayingFacts(inSoftware: _inSoftware, passedCheck: _passedCheck),
      l10n: l10n,
    );
    final PlayerSources(:rows, :tiers, :tier, :note) = shown;
    return StripOverRows(
      panel: panel,
      id: 'player.panel.sources',
      strip: tiers.isEmpty
          ? null
          : SourceFilterStrip(
              id: 'player.panel.tiers',
              single: true,
              filled: true,
              filters: shown.filters(l10n),
              onToggle: (chip) =>
                  setState(() => _wanted = PlayerSources.wantedBy(chip)),
            ),
      rows: SourceRowsView(
        // Another quality is another list, which opens on its own row.
        key: ValueKey(tier),
        id: 'player.panel.sources',
        sections: [SourceSection(id: 'all', rows: rows)],
        onPick: _pick,
        entry: data.currentSourceIndex,
        padding: panel.padding,
        leading: [
          if (note != null)
            PanelWords(
              note.text,
              PanelRowLook(context.nf, l10n),
              icon: note.icon,
            ),
        ],
      ),
    );
  }
}
