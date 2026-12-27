import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show DefaultMaterialLocalizations;
import 'package:skystream/common/settings/settings.dart'
    show settingEditsProvider;
import 'package:skystream/features/player/presentation/osd/panel/panel_pane.dart';

/// What the panel on mpv's screen has of the app, out of [container]. A setting
/// that isn't kept fails the test.
PanelApp panelAppOf(ProviderContainer container) => PanelApp(
  container: container,
  saver: (setting, {required rowId}) =>
      (value) => container
          .read(settingEditsProvider.notifier)
          .set(
            setting,
            value,
            onLost: (_, error) => throw StateError('$rowId is lost: $error'),
          ),
  act: (row) => throw UnimplementedError(row.id),
  words: () => const DefaultMaterialLocalizations(),
);
