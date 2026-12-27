import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/widgets.dart' show BuildContext;
import 'package:nightfall/nightfall.dart' show NfContext;
import 'package:skystream/common/settings/settings.dart'
    show SettingsReader, SettingsScope;

/// What the widget at [context] may ask for its rows: the device and the system
/// it is on, and [watch], its `ref`'s own.
///
/// A widget gives its `ref.watch` for what it draws, and follows it. It gives
/// `ref.read` for what it asks once, at a press.
SettingsScope settingsScopeOf(BuildContext context, SettingsReader watch) =>
    SettingsScope(
      device: context.nf.device,
      platform: defaultTargetPlatform,
      watch: watch,
    );
