import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderSubscription;
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:material_ui/material_ui.dart' show MaterialLocalizations;

import '../../../../../common/settings/settings.dart'
    show ActionRow, SettingValue, settingEditsProvider;
import '../../../../../common/sources/source_filter_strip.dart'
    show SourceFilter;
import '../../../../../l10n/generated/app_localizations.dart';
import '../../../../settings/settings.dart' show playerSettingsProvider;
import '../../screen/panel/panel_host.dart' show PanelParts;
import '../../view_models/player_metrics.dart' show DeviceClass;
import '../../view_models/player_panel_model.dart';
import '../osd_news.dart' show Selection;
import 'panel_face.dart';

/// What the pages need of the app beside the player: its settings, and its search
/// for subtitles.
final class PanelApp {
  const PanelApp({
    required this._container,
    required this.saver,
    required this.act,
    required this.words,
  });

  final ProviderContainer _container;

  /// What sets a setting.
  final ValueChanged<Object?> Function(
    SettingValue<Object?> setting, {
    required String rowId,
  })
  saver;

  /// Does what a row of Settings does at a press.
  final void Function(ActionRow row) act;

  /// What the system calls its own buttons.
  final MaterialLocalizations Function() words;

  /// The value of [provider] as it is now.
  T read<T>(ProviderListenable<T> provider) => _container.read(provider);
}

/// Where the focus can come in.
enum PanelStop { field, go, chips, list }

/// A line to type into, over the chips, with the button [go] beside it.
final class PanelField {
  const PanelField({
    required this.text,
    required this.caret,
    required this.hint,
    required this.go,
  });

  final String text;

  /// How many code units of [text] lie before it.
  final int caret;
  final String hint;

  /// What the button is called.
  final String go;
}

/// The options panel on mpv's screen, as a tab or a page in it sees it. It is
/// what `PanelHost` is in the app's own window.
abstract interface class PanelDesk {
  PanelParts get parts;
  PanelApp get app;
  DeviceClass get device;
  AppLocalizations get l10n;

  /// Closes the panel, from a page too. What takes the picture away or changes
  /// it, as another source does, closes first and picks then.
  void close();

  /// Shows [page] in the place of the tabs, or of the page there is. The panel
  /// disposes of it.
  void openPage(PanelPane page);

  /// Goes back to what [page] was opened from, with the focus where it was.
  void closePage(PanelPane page);
}

/// What a tab or a page of the panel lists, and what a press in it does.
///
/// It lives from the moment the tab is opened until another one is, also under a
/// page. It tells whenever it would list something else.
abstract class PanelPane extends ChangeNotifier {
  PanelPane(this.desk);

  final PanelDesk desk;
  AppLocalizations get l10n => desk.l10n;

  /// What a page is called. Null for a tab, which the strip names.
  String? get title => null;

  /// The chips over the list, and whether it is always one of them that is on.
  List<SourceFilter> get filters => const [];
  bool get isSingle => false;
  void toggle(SourceFilter filter) {}

  /// The line over the chips.
  PanelField? get field => null;

  /// The line has [text] now, with the caret after so many code units.
  void type(String text, int caret) {}

  /// The button beside the line, or Enter in it.
  void submit() {}

  /// Where the focus comes in.
  PanelStop get opensAt => PanelStop.list;

  /// Which list it is. Another one opens anew, on its own row.
  Object? get list => null;

  /// The rows as they are now. They are worked out once for each change.
  PaneRows get rows {
    if (_rows == null || _rowsIn != l10n) {
      _rowsIn = l10n;
      _rows = build();
    }
    return _rows!;
  }

  /// What a screen reader is told of the list as it comes: what stands in the
  /// place of rows.
  String? get news {
    final said = [
      for (final one in rows.alone)
        switch (one) {
          PanelNote(:final text) => text,
          PanelBlank(:final text) => text ?? l10n.loading,
          PanelComing() => l10n.loading,
          final String caption => caption,
          _ => null,
        },
    ].nonNulls;
    return said.isEmpty ? null : said.join('\n');
  }

  PaneRows? _rows;
  AppLocalizations? _rowsIn;

  @protected
  PaneRows build();

  /// The row [id] was pressed.
  void press(String id);

  /// The stepper [id] is to go a [step]. [held]: a key or a button stays down.
  void step(String id, PanelStep step, {required bool held}) {}

  // What it follows.

  final _followed = <Listenable>[];
  final _providers = <ProviderSubscription<Object?>>[];
  bool _isDisposed = false;
  bool get isDisposed => _isDisposed;

  /// Lists anew whenever [source] tells of a change, for as long as it lives.
  @protected
  T follow<T extends Listenable>(T source) {
    source.addListener(changed);
    _followed.add(source);
    return source;
  }

  /// As [follow], for a provider that changes by itself. One that is worked out
  /// from others would tell only with a frame of the app's, and there is none.
  @protected
  void followProvider(ProviderListenable<Object?> provider) =>
      _providers.add(desk.app._container.listen(provider, (_, _) => changed()));

  /// Lists anew when a setting of the player's is set, and once it is kept.
  @protected
  void followSettings() {
    followProvider(settingEditsProvider);
    followProvider(playerSettingsProvider);
  }

  /// Lists anew when the engine says anew what it can.
  @protected
  void followCapabilities() {
    final playback = desk.parts.playback;
    follow(Selection(playback, () => playback.capabilities));
  }

  @protected
  void changed() {
    if (_isDisposed) return;
    _rows = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    for (final source in _followed) {
      source.removeListener(changed);
    }
    for (final provider in _providers) {
      provider.close();
    }
    super.dispose();
  }
}

/// One whose rows are a [PanelContent], as most are. [V] is what they can ask for.
abstract class ContentPane<V extends Object> extends PanelPane {
  ContentPane(super.desk);

  @protected
  PanelContent<V> content();

  /// A row asks for [does].
  @protected
  void ask(V does);

  /// The content that [rows] are of.
  late PanelContent<V> _content;

  @override
  PaneRows build() => PaneRows.of(_content = content(), faceOf: faceOf);

  @protected
  RowFace faceOf(PanelRow<V> row) => PaneRows.face(row);

  @protected
  PanelRow<V>? rowOf(String id) {
    rows;
    return _content.rows.where((row) => row.id == id).firstOrNull;
  }

  @override
  void press(String id) {
    final row = rowOf(id);
    final does = row?.does;
    if (does == null || row is PanelOption<V> && row.busy) return;
    ask(does);
  }
}
