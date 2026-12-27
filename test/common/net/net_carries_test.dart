import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

void main() {
  // Handed in by start-up, the settings of the launch would be in force again
  // after a Restart (plan 6B, Ruling 6B-R12).
  test('start-up knows nothing of the DoH settings: their provider does', () {
    final bootstrap = File('lib/app/bootstrap/bootstrap.dart')
        .readAsStringSync();
    expect(bootstrap, isNot(contains('DohSettings')));
    expect(bootstrap, isNot(contains('dohResolverProvider')));
  });

  test("artwork's clearance comes from the provider, not the singleton", () {
    final source = File('lib/common/artwork/artwork_providers.dart')
        .readAsStringSync();
    expect(source, contains('clearanceHeadersProvider'));
    expect(source, isNot(contains('Clearance.instance')));
  });

  test("sky_net's pubspec lists only what its library imports", () {
    final pubspec = loadYaml(
      File('packages/sky_net/pubspec.yaml').readAsStringSync(),
    ) as YamlMap;
    final deps = (pubspec['dependencies'] as YamlMap).keys.toSet();
    expect(deps, isNot(contains('flutter')));
    expect(deps, isNot(contains('sky_core')));
    expect(deps, isNot(contains('challenge_browser')));
  });
}
