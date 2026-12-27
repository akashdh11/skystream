import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/app/bootstrap/bootstrap.dart' show tmdbHighRes;
import 'package:skystream/core/providers/device_info_provider.dart';

/// What start-up does with the device: the one copy of the high-res rule,
/// `tmdbHighRes` (decision 29).
void applyProfile(DeviceProfile p) => TmdbConfig.configure(
  highRes: tmdbHighRes(isTv: p.isTv, isDesktopOs: p.isDesktopOS),
);
const _root = 'https://image.tmdb.org/t/p';
const _standard = ['$_root/w1280', '$_root/w500', '$_root/w185', '$_root/w500'];
const _highRes = [
  '$_root/original',
  '$_root/w780',
  '$_root/h632',
  '$_root/w780',
];
void main() {
  tearDown(() => applyProfile(const DeviceProfile()));
  const cases = <String, (DeviceProfile, List<String>)>{
    'phone': (DeviceProfile(), _standard),
    'tablet': (DeviceProfile(isTablet: true), _standard),
    'tv': (DeviceProfile(isTv: true), _highRes),
    'desktop': (DeviceProfile(isDesktopOS: true), _highRes),
  };
  for (final MapEntry(key: name, value: (profile, urls)) in cases.entries) {
    test(
      '$name: backdrop, poster, profile and fallback sizes are unchanged',
      () {
        applyProfile(profile);
        expect([
          TmdbConfig.backdropSizeUrl,
          TmdbConfig.posterSizeUrl,
          TmdbConfig.profileSizeUrl,
          TmdbConfig.imageBaseUrl,
        ], urls);
      },
    );
  }
}
