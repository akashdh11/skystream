import '../plain.dart';

/// What the engine has to do, for whoever sees to it that it can (plan 5C, R4):
/// a system that ends what does nothing, and sleeps when nobody keeps it awake.
sealed class EngineNeed with Plain {
  const EngineNeed();

  factory EngineNeed.fromPlain(Object? plain) {
    final from = PlainReader(plain);
    return switch (from.read<String>('need')) {
      'atWork' => const AtWork(),
      'allWait' => AllWait(
        until: from.maybeMoment('until'),
        forNetwork: from.read('forNetwork'),
      ),
      'nothingLeft' => const NothingLeft(),
      _ => throw const NotReadable(),
    };
  }
}

/// Something loads, or is about to.
final class AtWork extends EngineNeed {
  const AtWork();

  @override
  Map<String, Object?> toPlain() => const {'need': 'atWork'};

  @override
  String toString() => 'AtWork';
}

/// Everything that is to go on waits.
final class AllWait extends EngineNeed {
  const AllWait({this.until, required this.forNetwork});

  /// When it goes on by itself. Null when it doesn't.
  final DateTime? until;

  /// Whether a network, or another one, lets it go on at once.
  final bool forNetwork;

  @override
  Map<String, Object?> toPlain() => {
    'need': 'allWait',
    'until': ?until?.millisecondsSinceEpoch,
    'forNetwork': forNetwork,
  };

  @override
  String toString() => 'AllWait($until, forNetwork: $forNetwork)';
}

/// Nothing is to go on: all are paused, have failed or are done, or wait for the
/// app.
final class NothingLeft extends EngineNeed {
  const NothingLeft();

  @override
  Map<String, Object?> toPlain() => const {'need': 'nothingLeft'};

  @override
  String toString() => 'NothingLeft';
}
