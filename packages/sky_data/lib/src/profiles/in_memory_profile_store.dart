import 'dart:async';

import 'profile.dart';
import 'profile_store.dart';

/// [ProfileStore] over a list, for tests. Its PINs are kept as they are.
final class InMemoryProfileStore implements ProfileStore {
  InMemoryProfileStore({
    List<Profile>? profiles,
    Map<String, String> pins = const {},
    DateTime Function()? clock,
  }) : _all = [
         ...?profiles,
         if (profiles == null) const Profile(id: Profile.firstId, position: 0),
       ],
       _pins = {...pins},
       _clock = clock ?? DateTime.now;

  /// How long the waits are, one after the other.
  static const List<Duration> waits = [
    Duration(seconds: 30),
    Duration(minutes: 1),
    Duration(minutes: 5),
    Duration(minutes: 15),
    Duration(hours: 1),
  ];

  /// How many tries there are before the first wait.
  static const int tries = 5;

  final List<Profile> _all;
  final Map<String, String> _pins;
  final Map<String, int> _wrong = {};
  final Map<String, DateTime> _until = {};
  final DateTime Function() _clock;
  final StreamController<void> _changes = StreamController.broadcast();
  int _made = 0;

  List<Profile> get _listed => [
    for (final profile in _all)
      profile.copyWith(hasPin: _pins.containsKey(profile.id)),
  ]..sort((a, b) => a.position.compareTo(b.position));

  @override
  Future<List<Profile>> list() async => _listed;

  @override
  Stream<List<Profile>> watch() => Stream.multi((listener) {
    final changes = _changes.stream.listen((_) => listener.add(_listed));
    listener
      ..onCancel = changes.cancel
      ..add(_listed);
  });

  void _change(String id, Profile Function(Profile) to) {
    final at = _all.indexWhere((profile) => profile.id == id);
    if (at < 0) return;
    _all[at] = to(_all[at]);
    _changes.add(null);
  }

  static String _nameOf(String name) {
    final trimmed = name.trim();
    if (!Profile.isName(trimmed)) {
      throw ArgumentError('A name has 1 to ${Profile.longestName} characters');
    }
    return trimmed;
  }

  @override
  Future<Profile> make({required String name, String? picture}) async {
    final trimmed = _nameOf(name);
    if (_all.length >= Profile.most) throw const ProfilesFull();
    final profile = Profile(
      id: (++_made).toRadixString(16).padLeft(32, '0'),
      position: _listed.last.position + 1,
      name: trimmed,
      picture: picture,
    );
    _all.add(profile);
    _changes.add(null);
    return profile;
  }

  @override
  Future<void> rename(String id, String name) async {
    final trimmed = _nameOf(name);
    _change(id, (profile) => profile.copyWith(name: trimmed));
  }

  @override
  Future<void> setPicture(String id, String? picture) async => _change(
    id,
    (profile) => Profile(
      id: profile.id,
      position: profile.position,
      name: profile.name,
      picture: picture,
    ),
  );

  @override
  Future<void> reorder(List<String> ids) async {
    final rest = [
      for (final profile in _listed)
        if (!ids.contains(profile.id)) profile.id,
    ];
    for (final (place, id) in [...ids, ...rest].indexed) {
      _change(id, (profile) => profile.copyWith(position: place));
    }
  }

  @override
  Future<void> setPin(String id, String? pin) async {
    if (pin != null && !RegExp(r'^\d{4}$').hasMatch(pin)) {
      throw ArgumentError('A PIN has four digits');
    }
    if (!_all.any((profile) => profile.id == id)) return;
    _wrong.remove(id);
    _until.remove(id);
    pin == null ? _pins.remove(id) : _pins[id] = pin;
    _changes.add(null);
  }

  @override
  Future<PinAnswer> checkPin(String id, String pin) async {
    final now = _clock();
    if (_until[id] case final until? when until.isAfter(now)) {
      return PinWait(until.difference(now));
    }
    if (!_pins.containsKey(id) || _pins[id] == pin) {
      _wrong.remove(id);
      _until.remove(id);
      return const PinRight();
    }
    final wrong = _wrong[id] = (_wrong[id] ?? 0) + 1;
    if (wrong < tries) return PinWrong(tries - wrong);
    final wait = waits[(wrong - tries).clamp(0, waits.length - 1)];
    _until[id] = now.add(wait);
    return PinWait(wait);
  }

  @override
  Future<void> remove(String id) async {
    if (id == Profile.firstId) throw ArgumentError('The first one stays');
    await forget(id);
  }

  @override
  Future<void> forget(String id) async {
    _pins.remove(id);
    _wrong.remove(id);
    _until.remove(id);
    if (id != Profile.firstId) _all.removeWhere((profile) => profile.id == id);
    _changes.add(null);
  }

  @override
  Future<void> eraseLeft() async {}
}
