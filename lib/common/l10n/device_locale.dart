import 'dart:ui' show Locale;

import 'package:flutter/widgets.dart'
    show WidgetsBinding, WidgetsBindingObserver;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/common/l10n/app_locale.dart';

part 'device_locale.g.dart';

/// The language the app speaks while none is saved: [resolveAppLocale] over the
/// device's language list, kept up to date as the device's language changes.
///
/// Settings names it under "System default", also while another language is
/// saved, when `appLocaleProvider` has that one. It lives as long as somebody
/// shows it.
@riverpod
class DeviceLocale extends _$DeviceLocale with WidgetsBindingObserver {
  @override
  Locale build() {
    final binding = WidgetsBinding.instance..addObserver(this);
    ref.onDispose(() => binding.removeObserver(this));
    return _ofDevice();
  }

  @override
  void didChangeLocales(List<Locale>? locales) => state = _ofDevice();

  static Locale _ofDevice() => resolveAppLocale(
    saved: null,
    deviceLocales: WidgetsBinding.instance.platformDispatcher.locales,
  );
}
