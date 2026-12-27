import 'dart:async' show FutureOr, unawaited;

import 'package:sky_data/sky_data.dart'
    show LegacyPrefsSource, PrefKeys, Preferences;
import 'package:sky_net/sky_net.dart' show DohProvider, DohSettings;
import 'package:skystream/common/data/legacy_prefs_source.dart'
    show AppLegacyPrefsSource;
import 'package:skystream/core/logger/app_logger.dart' show talker;

/// Where the DoH settings are kept between launches.
abstract interface class DohSettingsStore {
  /// The saved settings: DoH off, Cloudflare and no custom URL where nothing is
  /// saved.
  ///
  /// They are there at once wherever the store has them at hand. It fails when
  /// the store cannot be read. The caller decides what that means.
  FutureOr<DohSettings> load();

  /// Saves [s] for the next launch, all of it as one change.
  Future<void> save(DohSettings s);

  /// The settings each time somebody changes them, whoever it is, and once for
  /// one [save]. What [load] gives is no change.
  Stream<DohSettings> get changes;
}

/// The app's DoH settings, in [Preferences] with all the others (plan 6B, Ruling
/// 6B-R11).
///
/// v2 kept them in its legacy SharedPreferences, under the same three names. The
/// first [load] copies them from there, once: [PrefKeys.dohEnabled] is written
/// last, and while it is absent nothing has been copied. So a launch that dies
/// half way copies again, and every launch after the copy leaves v2's store
/// closed. A fresh install copies "off", for the same reason.
final class PrefsDohSettingsStore implements DohSettingsStore {
  /// The settings in [_prefs], copied from [_v2] if they aren't there yet.
  PrefsDohSettingsStore(this._prefs, {this._v2 = const AppLegacyPrefsSource()});

  final Preferences _prefs;
  final LegacyPrefsSource _v2;

  /// What this launch found in v2's store, if it had to look.
  DohSettings? _found;

  @override
  FutureOr<DohSettings> load() => _kept ?? _copy();

  /// What the preferences hold, or null before there was a copy or a choice.
  DohSettings? get _kept {
    final enabled = _prefs.peek(PrefKeys.dohEnabled);
    return enabled == null
        ? null
        : DohSettings(
            enabled: enabled,
            provider: _providerNamed(_prefs.peek(PrefKeys.dohProvider)),
            customUrl: _prefs.peek(PrefKeys.dohCustomUrl),
          );
  }

  /// Reads v2's settings, and answers with them before they are written: the
  /// first connection waits for the answer.
  Future<DohSettings> _copy() async {
    final (enabled, provider, customUrl) = await (
      _v2.get(PrefKeys.dohEnabled.name),
      _v2.get(PrefKeys.dohProvider.name),
      _v2.get(PrefKeys.dohCustomUrl.name),
    ).wait;
    // Somebody was faster than the disk: that choice stands.
    if (_kept case final chosen?) return chosen;
    final found = _found = DohSettings(
      enabled: enabled == true,
      provider: _providerNamed(provider),
      customUrl: customUrl is String ? customUrl : '',
    );
    unawaited(_keep(found));
    return found;
  }

  Future<void> _keep(DohSettings found) async {
    try {
      await Future.wait([
        _prefs.set(PrefKeys.dohCustomUrl, found.customUrl),
        _prefs.set(PrefKeys.dohProvider, found.provider.name),
      ]);
      if (_kept == null) await _prefs.set(PrefKeys.dohEnabled, found.enabled);
    } on Object catch (error) {
      // They hold for this launch all the same, and the next one copies again.
      talker.warning(
        "v2's DNS over HTTPS settings are not copied (${error.runtimeType})",
      );
    }
  }

  @override
  Future<void> save(DohSettings s) => Future.wait([
    // Started together, so that nobody sees one without the others, and two
    // saves in a row reach each name in their order. The address first: an app
    // that is killed between two writes has no service without one.
    _prefs.set(PrefKeys.dohCustomUrl, s.customUrl),
    _prefs.set(PrefKeys.dohProvider, s.provider.name),
    _prefs.set(PrefKeys.dohEnabled, s.enabled),
  ]);

  @override
  Stream<DohSettings> get changes => Stream.multi((listener) {
    var told = _kept;
    // Each name's change is heard after the save that made it has set all
    // three, so the first of them tells all.
    void tell(Object? _) {
      final now = _kept;
      if (now == null) return;
      final before = told ?? _found;
      told = now;
      if (now != before) listener.add(now);
    }

    final names = [
      _prefs.watch(PrefKeys.dohEnabled).listen(tell),
      _prefs.watch(PrefKeys.dohProvider).listen(tell),
      _prefs.watch(PrefKeys.dohCustomUrl).listen(tell),
    ];
    listener.onCancel = () =>
        Future.wait([for (final name in names) name.cancel()]);
  });
}

/// The provider stored as [name], and Cloudflare for one that this version
/// doesn't know.
DohProvider _providerNamed(Object? name) => DohProvider.values.firstWhere(
  (provider) => provider.name == name,
  orElse: () => DohProvider.cloudflare,
);
