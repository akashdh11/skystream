import 'package:flutter/foundation.dart';

/// Tells of [always], and of [whileUp] for as long as [isUp] says so.
///
/// Many of the player's values are worked out only while somebody listens to
/// them. A layer that is hidden doesn't, so a film that plays costs nothing.
final class OsdNews extends ChangeNotifier {
  OsdNews({
    required this._always,
    required this._isUp,
    this._whileUp = const [],
  });

  final List<Listenable> _always;
  final List<Listenable> _whileUp;
  final bool Function() _isUp;
  bool _hearsAll = false;

  @override
  void addListener(VoidCallback listener) {
    if (!hasListeners) {
      for (final source in _always) {
        source.addListener(_onAlways);
      }
      _hear(_isUp());
    }
    super.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    final listened = hasListeners;
    super.removeListener(listener);
    if (!listened || hasListeners) return;
    for (final source in _always) {
      source.removeListener(_onAlways);
    }
    _hear(false);
  }

  void _onAlways() {
    _hear(_isUp());
    notifyListeners();
  }

  void _hear(bool all) {
    if (all == _hearsAll) return;
    _hearsAll = all;
    for (final source in _whileUp) {
      all
          ? source.addListener(notifyListeners)
          : source.removeListener(notifyListeners);
    }
  }
}

/// Tells what the thing tells that [_current] gives, which can be another one
/// whenever [_by] tells.
final class Following extends ChangeNotifier {
  Following(this._by, this._current);

  final Listenable _by;
  final Listenable? Function() _current;
  Listenable? _heard;

  @override
  void addListener(VoidCallback listener) {
    if (!hasListeners) {
      _by.addListener(_follow);
      _hear(_current());
    }
    super.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    final listened = hasListeners;
    super.removeListener(listener);
    if (!listened || hasListeners) return;
    _by.removeListener(_follow);
    _hear(null);
  }

  void _follow() => _hear(_current());

  void _hear(Listenable? to) {
    if (identical(to, _heard)) return;
    _heard?.removeListener(notifyListeners);
    _heard = to?..addListener(notifyListeners);
  }
}

/// What [_select] takes out of [_from], which changes more often than that. It
/// listens only while somebody listens to it.
final class Selection<T> extends ChangeNotifier implements ValueListenable<T> {
  Selection(this._from, this._select);

  final Listenable _from;
  final T Function() _select;
  late T _value;

  @override
  T get value => hasListeners ? _value : _select();

  @override
  void addListener(VoidCallback listener) {
    if (!hasListeners) {
      _from.addListener(_changed);
      _value = _select();
    }
    super.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    final listened = hasListeners;
    super.removeListener(listener);
    if (listened && !hasListeners) _from.removeListener(_changed);
  }

  void _changed() {
    final value = _select();
    if (value == _value) return;
    _value = value;
    notifyListeners();
  }
}
