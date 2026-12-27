import 'dart:async';

import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/common/browse/left_place.dart';
import 'package:skystream/common/browse/shared_title.dart';
import 'package:skystream/common/data/data_providers.dart'
    show secureStoreProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/l10n/app_locale.dart' show appLocaleProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/common/playback/running_film.dart';
import 'package:skystream/features/remote/application/remote_app.dart';
import 'package:skystream/features/remote/application/remote_host_control.dart';
import 'package:skystream/features/remote/application/remote_providers.dart';
import 'package:skystream/features/remote/application/remote_session.dart';
import 'package:skystream/features/remote/data/remote_dial.dart';
import 'package:skystream/features/remote/data/tv_sound.dart';
import 'package:skystream/features/remote/domain/nearby.dart';

import '../../../support/memory_secure_store.dart';

/// A home network in memory: who announces is found, at this machine.
final class HomeNetwork {
  final _hosts = <String, NearbyHost>{};
  final _changes = StreamController<void>.broadcast(sync: true);

  /// Why nobody may say or look for anything, or null.
  NearbyFault? fault;

  /// What an announcement waits for, as for a network that isn't there yet.
  Future<void>? answers;

  Nearby get nearby => _HomeNearby(this);

  void _set(String id, NearbyHost? host) {
    host == null ? _hosts.remove(id) : _hosts[id] = host;
    _changes.add(null);
  }
}

final class _HomeNearby implements Nearby {
  _HomeNearby(this._home);

  final HomeNetwork _home;
  String? _said;

  @override
  Future<void> announce({
    required String name,
    required String id,
    required int port,
  }) async {
    if (_home.fault case final fault?) throw fault;
    if (_home.answers case final answers?) await answers;
    _said = id;
    _home._set(
      id,
      NearbyHost(id: id, name: name, address: '127.0.0.1', port: port),
    );
  }

  @override
  Future<void> withdraw() async {
    if (_said case final said?) _home._set(said, null);
    _said = null;
  }

  @override
  Stream<List<NearbyHost>> find() async* {
    if (_home.fault case final fault?) throw fault;
    yield const [];
    yield [..._home._hosts.values];
    await for (final _ in _home._changes.stream) {
      yield [..._home._hosts.values];
    }
  }
}

/// What the phone's orders did on the device.
final class DoneThere implements RemoteApp {
  final List<String> done = [];

  /// The titles that arrived.
  final List<SharedTitle> titles = [];
  final List<LeftPlace?> lefts = [];

  /// Whether it does what it is asked.
  bool takes = true;

  @override
  Future<void> comeForward() async {}

  @override
  void openSearchField() => done.add('search field');

  @override
  void openRemote() => done.add('remote');

  @override
  void leavePlayer() {
    if (!takes) throw StateError('no player');
    done.add('leave player');
  }

  @override
  void play(SharedTitle title, {LeftPlace? left}) {
    titles.add(title);
    lefts.add(left);
  }
}

final class TabNavigator extends Fake implements AppNavigator {
  final List<AppDestination> tabs = [];

  @override
  void openTab(AppDestination d) => tabs.add(d);
}

final class FakeTvSound implements TvSound {
  int? level = 30;
  final _changes = StreamController<int>.broadcast();

  @override
  Stream<int> get changes => _changes.stream;

  @override
  Future<int?> read() async => level;

  @override
  Future<void> write(int percent) async => level = percent;

  /// The TV's own remote changes it.
  void turn(int percent) {
    level = percent;
    _changes.add(percent);
  }
}

DeviceFacts _facts({required bool isTv}) => DeviceFacts(
  isTv: isTv,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 4096,
);

/// The TV of a test, with its port open once [open] is done.
final class TestTv {
  /// It asks for [port], or takes any free one: this machine may have another
  /// SkyStream with the usual one open.
  TestTv(HomeNetwork home, {MemorySecureStore? store, int port = 0})
    : store = store ?? MemorySecureStore() {
    container = ProviderContainer(
      overrides: [
        secureStoreProvider.overrideWithValue(this.store),
        deviceFactsProvider.overrideWithValue(_facts(isTv: true)),
        ownNameProvider.overrideWith((_) => 'Living room TV'),
        nearbyProvider.overrideWithValue(home.nearby),
        remotePortProvider.overrideWithValue(port),
        remoteAppProvider.overrideWithValue(app),
        appNavigatorProvider.overrideWithValue(navigator),
        runningFilmProvider.overrideWithValue(films),
        tvSoundProvider.overrideWithValue(sound),
        appLocaleProvider.overrideWithValue(const Locale('en')),
      ],
    );
    addTearDown(container.dispose);
  }

  final MemorySecureStore store;
  late final ProviderContainer container;
  final app = DoneThere();
  final navigator = TabNavigator();
  final films = RunningFilms();
  final sound = FakeTvSound();

  RemoteHostControl get control =>
      container.read(remoteHostControlProvider.notifier);
  RemoteHostState get state => container.read(remoteHostControlProvider);

  Future<void> open({bool showsDigits = true}) async {
    if (showsDigits) control.showDigits(isOpen: true);
    await control.switchTo(isOn: true);
    expect(state.isOpen, isTrue);
  }
}

/// The phone of a test.
final class TestPhone {
  ///
  /// [watches] is its patience with a device that plays nothing, where it follows
  /// what plays there while its remote is closed.
  TestPhone(
    HomeNetwork home, {
    MemorySecureStore? store,
    ({Duration asks, Duration withoutFilm})? watches,
    RemoteDial dial = const HomeDial(takesOwn: true),
  }) : store = store ?? MemorySecureStore() {
    container = ProviderContainer(
      overrides: [
        secureStoreProvider.overrideWithValue(this.store),
        deviceFactsProvider.overrideWithValue(_facts(isTv: false)),
        ownNameProvider.overrideWith((_) => 'My phone'),
        nearbyProvider.overrideWithValue(home.nearby),
        remoteDialProvider.overrideWithValue(dial),
        if (watches != null) watchTimesProvider.overrideWithValue(watches),
        remoteAppProvider.overrideWithValue(app),
      ],
    );
    addTearDown(container.dispose);
  }

  final MemorySecureStore store;
  late final ProviderContainer container;
  final app = DoneThere();

  RemoteSession get session => container.read(remoteSessionProvider.notifier);
  RemoteSessionState get state => container.read(remoteSessionProvider);

  /// Waits until the session is as [isSo] says.
  Future<RemoteSessionState> until(
    bool Function(RemoteSessionState now) isSo,
  ) async {
    final done = Completer<RemoteSessionState>();
    final listening = container.listen(remoteSessionProvider, (_, now) {
      if (isSo(now) && !done.isCompleted) done.complete(now);
    }, fireImmediately: true);
    try {
      return await done.future.timeout(const Duration(seconds: 20));
    } finally {
      listening.close();
    }
  }
}
