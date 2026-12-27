import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:nightfall/nightfall.dart' show FormFactor;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/app/router/settings_location.dart'
    show settingsLocation;
import 'package:skystream/app/settings/settings_tree_provider.dart';
import 'package:skystream/common/settings/settings.dart'
    show SettingsReader, SettingsScope;

part 'settings_spelling.g.dart';

/// Whether Settings has two panes, its list and a page side by side, in a window
/// of a form factor.
typedef SettingsTwoPanes = bool Function(FormFactor formFactor);

/// Which windows show Settings in two panes. The router's redirect, the shell
/// and the route table all go by this one answer, so what is drawn and how the
/// location is spelled can't differ.
///
/// A TV has them, and tablets and computers in a window wide enough
/// ([FormFactor.twoPaneSettings]).
@Riverpod(keepAlive: true)
SettingsTwoPanes settingsTwoPanes(Ref ref) =>
    (formFactor) => formFactor.twoPaneSettings;

/// Where [uri] has to go in a window of [formFactor], when it is a location of
/// Settings that leads to nothing on this device or has another layout's
/// spelling (`settingsLocation`). Null when it can stay, and for a location
/// elsewhere.
///
/// Everything is asked once, with [read], and nothing is followed. It reads the
/// tree of Settings for an address with a place in it alone.
String? settingsLocationHere(
  Uri uri, {
  required FormFactor formFactor,
  required SettingsReader read,
}) => settingsLocation(
  uri,
  twoPanes: read(settingsTwoPanesProvider)(formFactor),
  nearest: (place) => read(settingsTreeProvider).nearest(
    place,
    SettingsScope(
      device: formFactor.device,
      platform: defaultTargetPlatform,
      watch: read,
    ),
  ),
);
