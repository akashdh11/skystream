/// Home's first provider, chosen without asking (plan 7B, Task 1): who has just
/// installed their first extension finds Home filled, not a question.
library;

import 'dart:async' show Timer, unawaited;

import 'package:clock/clock.dart' show clock;
import 'package:flutter/foundation.dart' show immutable, visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderSubscription;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId;
import 'package:sky_data/sky_data.dart' show ImportStep;
import 'package:skystream/common/data/data_providers.dart'
    show v2ImporterProvider;
import 'package:skystream/common/extensions/adult_plugins.dart'
    show adultCheckProvider;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableState;
import 'package:skystream/common/home/home_choice.dart';
import 'package:skystream/common/home/home_providers.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'home_starter.g.dart';

/// The app's [HomeStarter].
@Riverpod(keepAlive: true)
HomeStarter homeStarter(Ref ref) {
  final starter = HomeStarter(
    ref.container,
    // Asked only once the view has given a value, so the stores are open.
    isChoiceKnown: () async {
      final importer = ref.read(v2ImporterProvider);
      return importer.peekDone() &&
          !(await importer.missing()).steps.contains(ImportStep.settings);
    },
    isAdult: (plugin) async =>
        await ref.read(adultCheckProvider)(plugin) ?? false,
  );
  ref.onDispose(starter.dispose);
  return starter;
}

/// What Home's starter makes of the view, for Home: whether to wait for it, or to
/// ask.
@immutable
final class HomeStartState {
  /// [isOn] once the starter has begun, and [passedOver] the view it has looked
  /// at last without anything to choose, now or as more of it loads.
  const HomeStartState({this.isOn = false, this.passedOver});

  final bool isOn;
  final HomeProviders? passedOver;

  /// Whether the starter may still choose one of [view], so that Home, while
  /// nobody has chosen, shows its loading and no question.
  bool mayChooseFrom(HomeProviders view) => isOn && passedOver != view;

  @override
  bool operator ==(Object other) =>
      other is HomeStartState &&
      other.isOn == isOn &&
      other.passedOver == passedOver;

  @override
  int get hashCode => Object.hash(isOn, passedOver);
}

/// The [HomeStartState], which [HomeStarter] alone writes.
@Riverpod(keepAlive: true)
class HomeStart extends _$HomeStart {
  @override
  HomeStartState build() => const HomeStartState();

  /// The starter has begun.
  void begin() => state = const HomeStartState(isOn: true);

  /// The starter found nothing to choose in [view].
  void passOver(HomeProviders view) =>
      state = HomeStartState(isOn: true, passedOver: view);

  /// The starter can't go on.
  void end() => state = const HomeStartState();
}

/// Chooses Home's provider while nobody has: the first that is ready, as if the
/// person had picked it.
///
/// - **Which one:** the first ready entry in the Home-providers view's own
///   order, once no entry before it is still pending. Else it would hang on
///   which extension loads fastest. An entry that loads longer than [patience]
///   is waited for no more: a CloudStream one may take two minutes, and one whose
///   engine doesn't start stays pending for good. If it gets ready before
///   anything is chosen, it counts again.
/// - **Never one with adult titles** (`saysAdult`), nor one whose own words
///   can't be read. If only such ones are there, Home asks as before.
/// - **Only over [HomeUnchosen].** A person's "none" stays, and so does a choice
///   whose provider has gone: Home says so and offers another.
/// - **Not before version 2's settings are here:** its own choice comes with
///   them, and a value written before would keep that out. An import put off for
///   this launch leaves Home asking, and so do settings that were given up: a
///   later version may still bring them.
/// - **A launch without extensions** lists nothing, so nothing is chosen.
///
/// Home asks only for what the starter leaves it ([HomeStartState]): until a view
/// has been looked at, and while an entry before the first ready one still loads,
/// it shows its loading.
///
/// It listens to the view only while nothing is chosen. The listener is the
/// container's, since the first repository is added while Home is covered, when
/// nothing else keeps the view going (Ruling 3D-37(a)).
class HomeStarter {
  HomeStarter(
    this._container, {
    required this._isChoiceKnown,
    required this._isAdult,
  });

  /// How long an entry may load before Home goes on without it.
  @visibleForTesting
  static const Duration patience = Duration(seconds: 10);

  final ProviderContainer _container;

  /// Whether nothing of version 2's own choice is still to come.
  final Future<bool> Function() _isChoiceKnown;
  final Future<bool> Function(ExtensionId plugin) _isAdult;

  ProviderSubscription<HomeChoiceState>? _choice;
  ProviderSubscription<AsyncValue<HomeProviders>>? _view;

  /// The view to look at next, or null when the last one has been seen.
  HomeProviders? _next;
  bool _isLooking = false;

  /// When each entry that loads was first seen to, by its id, on [_watch].
  final Map<String, Duration> _loadsSince = {};
  final Stopwatch _watch = clock.stopwatch()..start();

  /// Looks once more when the entry that is waited for has had its time.
  Timer? _again;

  /// Follows Home's choice from now on. Start-up calls it once, when the stores
  /// are open.
  void start() {
    if (_choice != null) return;
    _container.read(homeStartProvider.notifier).begin();
    _choice = _container.listen(
      homeChoiceProvider,
      (_, choice) => _follow(choice),
      fireImmediately: true,
    );
  }

  void dispose() {
    _choice?.close();
    _leaveView();
  }

  void _follow(HomeChoiceState choice) {
    if (choice is! HomeUnchosen) return _leaveView();
    _view ??= _container.listen(homeProvidersProvider, (_, next) {
      if (next case AsyncData(:final value)) {
        _next = value;
        unawaited(_look());
      }
    }, fireImmediately: true);
  }

  void _leaveView() {
    _view?.close();
    _view = null;
    _next = null;
    _again?.cancel();
    _loadsSince.clear();
  }

  /// Looks at the newest view, one look at a time, until one has a provider to
  /// choose or there is no newer one.
  Future<void> _look() async {
    if (_isLooking) return;
    _isLooking = true;
    try {
      while (_next != null) {
        final view = _next!;
        _next = null;
        _again?.cancel();
        final (:first, :wait) = await _firstOf(view);
        // Chosen meanwhile, or closed.
        if (_view == null) return;
        // The view has changed meanwhile: what was ready may have gone.
        if (_next != null) continue;
        if (first != null) {
          await _container.read(homeChoiceProvider.notifier).choose(first);
        } else if (wait != null) {
          _again = Timer(wait, () {
            _next ??= view;
            unawaited(_look());
          });
        } else {
          _container.read(homeStartProvider.notifier).passOver(view);
        }
      }
    } on Object catch (error) {
      talker.warning(
        "Home's first provider could not be chosen (${error.runtimeType})",
      );
      if (_view != null) _container.read(homeStartProvider.notifier).end();
    } finally {
      _isLooking = false;
    }
  }

  /// The provider of [view] to choose, or null, and then how long one that comes
  /// before every other may still load, if there is one.
  Future<({HomeProvider? first, Duration? wait})> _firstOf(
    HomeProviders view,
  ) async {
    const nothing = (first: null, wait: null);
    // Never in the turn the view was heard in: that may still be making it.
    await null;
    if (view.isEmpty || !await _isChoiceKnown()) return nothing;
    final now = _watch.elapsed;
    final loading = {
      for (final entry in view.providers)
        if (entry.state == SearchableState.pending) entry.id,
    };
    _loadsSince.removeWhere((id, _) => !loading.contains(id));
    for (final id in loading) {
      _loadsSince.putIfAbsent(id, () => now);
    }
    final adult = <ExtensionId, bool>{};
    for (final entry in view.providers) {
      switch (entry.state) {
        case SearchableState.pending:
          // Gone when somebody has chosen while an extension was looked at.
          final left = patience - (now - (_loadsSince[entry.id] ?? now));
          if (left > Duration.zero) return (first: null, wait: left);
        case SearchableState.failed:
          continue;
        case SearchableState.ready:
          if (!(adult[entry.plugin] ??= await _isPassedOver(entry.plugin))) {
            return (first: entry, wait: null);
          }
      }
    }
    return nothing;
  }

  Future<bool> _isPassedOver(ExtensionId plugin) async {
    try {
      return await _isAdult(plugin);
    } on Object catch (error) {
      talker.warning(
        'Home passes over an extension: what it says of its types could not be '
        'read (${error.runtimeType})',
      );
      return true;
    }
  }
}
