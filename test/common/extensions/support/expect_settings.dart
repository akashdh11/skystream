import 'package:flutter_test/flutter_test.dart';

/// Expects [settings] to be [wanted], each value of its type. Where it isn't, it
/// says which one, and no value: a password may be among them.
void expectSettings(
  Map<String, Object?> settings,
  Map<String, Object?> wanted, {
  String when = '',
}) {
  expect(settings.keys.toSet(), wanted.keys.toSet(), reason: when);
  for (final MapEntry(:key, :value) in wanted.entries) {
    final now = settings[key];
    expect(
      equals(value).matches(now, {}) && value is int == now is int,
      isTrue,
      reason: 'the value of $key $when',
    );
  }
}
