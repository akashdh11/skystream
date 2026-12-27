/// What mpv said last of its properties, whether it told it by itself or was
/// asked. One of these serves the engine for as long as it lives.
final class MpvValues {
  final Map<String, Object?> _all = {};

  Object? operator [](String property) => _all[property];
  void operator []=(String property, Object? value) => _all[property] = value;

  void addAll(Map<String, Object?> values) => _all.addAll(values);

  /// Another mpv starts from nothing.
  void clear() => _all.clear();

  /// Whether mpv said yes. No also stands for a property without a value.
  bool isTrue(String property) => _all[property] == true;

  /// A number, or null when the property has none. Nor is one without an end a
  /// number to work with: a broken header may claim it.
  double? number(String property) => switch (_all[property]) {
    final num number when number.isFinite => number.toDouble(),
    _ => null,
  };
}
