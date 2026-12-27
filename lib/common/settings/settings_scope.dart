import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:nightfall/nightfall.dart' show DeviceClass;

/// All that a settings row may ask: what it is shown on, and what it follows.
///
/// The screens give each row one of its own, over the row's `ref`. A test gives
/// one over a container.
abstract interface class SettingsScope {
  /// A scope with these answers.
  ///
  /// [watch] is a `ref`'s own `watch` for what is drawn, and its `read` for a
  /// question that is asked once, such as what there is to pick from when a row
  /// is pressed, or whether an address leads anywhere.
  const factory SettingsScope({
    required DeviceClass device,
    required TargetPlatform platform,
    required T Function<T>(ProviderListenable<T> provider) watch,
  }) = _SettingsScope;

  /// The kind of device the app runs on.
  DeviceClass get device;

  /// The system it runs on.
  TargetPlatform get platform;

  /// The value of [provider], followed: a change draws this row again. Asked by
  /// a [SettingsCondition], it is the page's list of rows that is made again.
  T watch<T>(ProviderListenable<T> provider);
}

final class _SettingsScope implements SettingsScope {
  const _SettingsScope({
    required this.device,
    required this.platform,
    required T Function<T>(ProviderListenable<T> provider) watch,
  }) : _watch = watch;

  @override
  final DeviceClass device;

  @override
  final TargetPlatform platform;

  final T Function<T>(ProviderListenable<T> provider) _watch;

  @override
  T watch<T>(ProviderListenable<T> provider) => _watch(provider);
}

/// Whether something is shown: a row, or one option of a row.
typedef SettingsCondition = bool Function(SettingsScope scope);

/// Shown on phones and tablets.
bool onTouch(SettingsScope scope) =>
    scope.device == DeviceClass.phone || scope.device == DeviceClass.tablet;

/// Shown on a TV.
bool onTv(SettingsScope scope) => scope.device == DeviceClass.tv;

/// Shown on everything but a TV.
bool offTv(SettingsScope scope) => !onTv(scope);

/// Shown on macOS, Windows and Linux.
bool onDesktop(SettingsScope scope) => scope.device == DeviceClass.desktop;

/// Shown on Android, its TVs included.
bool onAndroid(SettingsScope scope) => scope.platform == TargetPlatform.android;
