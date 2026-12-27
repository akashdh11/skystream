import 'dart:async';
import 'dart:io' show NetworkInterface, InternetAddressType, SocketException;

import 'package:flutter/foundation.dart';
import 'package:nightfall/nightfall.dart' show ArtworkKind;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show Episode, MultimediaItem;
import 'package:skystream/common/artwork/artwork_providers.dart'
    show artworkUrlResolverProvider, skyImageCacheManagerProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/l10n/app_locale.dart' show appLocaleProvider;
import 'package:skystream/common/l10n/app_texts.dart' show textsIn;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/common/playback/running_film.dart'
    show runningFilmProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/remote/application/remote_app.dart';
import 'package:skystream/features/remote/application/remote_pairings_store.dart';
import 'package:skystream/features/remote/application/remote_providers.dart';
import 'package:skystream/features/remote/application/remote_steering.dart';
import 'package:skystream/features/remote/data/remote_host.dart';
import 'package:skystream/features/remote/data/remote_wire.dart';
import 'package:skystream/features/remote/data/tv_sound.dart';
import 'package:skystream/features/remote/domain/home_address.dart';
import 'package:skystream/features/remote/domain/nearby.dart';
import 'package:skystream/features/remote/domain/remote_message.dart'
    show PictureNews;
import 'package:skystream/features/remote/domain/remote_pairings.dart';

part 'remote_host_control.g.dart';

/// How the open port stands, for the remote's page on the device.
@immutable
final class RemoteHostState {
  const RemoteHostState({
    this.isOpen = false,
    this.hasFailed = false,
    this.id = '',
    this.name = '',
    this.port = 0,
    this.addresses = const [],
    this.digits,
    this.isSpent = false,
    this.fault,
    this.connected = const {},
    this.hasHadAPhone = false,
  });

  /// Whether phones can reach the device now.
  final bool isOpen;

  /// The system gave no port.
  final bool hasFailed;

  final String id;

  /// What the phones call it.
  final String name;
  final int port;

  /// Where it is in its networks.
  final List<String> addresses;

  /// Those that pair now, while the page is open.
  final String? digits;

  /// Too many were wrong: somebody is turned away, or the digits have gone.
  final bool isSpent;

  /// Why phones can't find it by themselves, or null when they can.
  final NearbyFault? fault;

  /// The phones that have a line now, by their ids.
  final Set<String> connected;

  /// Whether one has come since it was opened.
  final bool hasHadAPhone;

  RemoteHostState _with({
    String? Function()? digits,
    bool? isSpent,
    NearbyFault? Function()? fault,
    Set<String>? connected,
    List<String>? addresses,
  }) => RemoteHostState(
    isOpen: isOpen,
    id: id,
    name: name,
    port: port,
    addresses: addresses ?? this.addresses,
    digits: digits == null ? this.digits : digits(),
    isSpent: isSpent ?? this.isSpent,
    fault: fault == null ? this.fault : fault(),
    connected: connected ?? this.connected,
    hasHadAPhone: hasHadAPhone || (connected?.isNotEmpty ?? false),
  );

  @override
  String toString() => 'RemoteHostState(isOpen: $isOpen)';
}

/// The device that a phone steers: opens its port and announces it while
/// [switchTo] says so, gives each phone's line its [RemoteSteering], and shows
/// the digits while the page is open that shows them.
@Riverpod(keepAlive: true)
class RemoteHostControl extends _$RemoteHostControl {
  RemoteHost? _host;
  final Map<SealedLine, String> _lines = {};

  /// Whether the page that shows the digits is open.
  bool _isPairing = false;

  bool _wanted = false;
  Future<void> _last = Future.value();

  @override
  RemoteHostState build() {
    ref.onDispose(() {
      _wanted = false;
      final host = _host;
      _host = null;
      if (host != null) unawaited(host.close());
    });
    return const RemoteHostState();
  }

  /// Opens the port, or closes it. One after the other, whoever asks meanwhile.
  Future<void> switchTo({required bool isOn}) {
    _wanted = isOn;
    return _last = _last.then((_) => _follow());
  }

  Future<void> _follow() async {
    if (!ref.mounted || _wanted == (_host != null)) return;
    try {
      await (_wanted ? _open() : _close());
    } on Object catch (error) {
      talker.warning('Remote: the port did not follow (${error.runtimeType})');
      if (ref.mounted) state = const RemoteHostState(hasFailed: true);
    }
  }

  Future<void> _open() async {
    final pairings = await ref.read(pairingsStoreProvider.future);
    final name = await ref.read(ownNameProvider.future);
    if (!ref.mounted || !_wanted) return;
    final host = RemoteHost(
      id: pairings.id,
      name: name,
      phones: _Phones(ref),
      onLine: (phoneId, line) => unawaited(_steer(phoneId, line)),
      onDigits: _digitsChanged,
    );
    final addresses = await _homeAddresses();
    final int port;
    try {
      port = await host.open(port: ref.read(remotePortProvider));
    } on SocketException {
      if (ref.mounted) state = const RemoteHostState(hasFailed: true);
      return;
    }
    if (!ref.mounted || !_wanted) return host.close();
    _host = host;
    state = RemoteHostState(
      isOpen: true,
      id: pairings.id,
      name: name,
      port: port,
      addresses: addresses,
      connected: {..._lines.values},
    );
    if (_isPairing) host.startPairing();
    _said = _announce(host);
  }

  /// The last announcement, over once the system has answered it. Nothing waits
  /// for that but the withdrawal, and not for long: without a network Android
  /// answers only once there is one.
  Future<void> _said = Future.value();
  static const _patience = Duration(seconds: 2);

  Future<void> _announce(RemoteHost host) async {
    NearbyFault? fault;
    try {
      await ref
          .read(nearbyProvider)
          .announce(name: state.name, id: state.id, port: state.port);
    } on NearbyFault catch (error) {
      fault = error;
    } on Object catch (error) {
      talker.warning('Remote: not announced (${error.runtimeType})');
      fault = NearbyFault.unavailable;
    }
    if (!ref.mounted || !identical(host, _host)) return;
    state = state._with(fault: () => fault);
  }

  /// Looks again how the device stands in its network, as its page comes back
  /// into sight: a permission may have been given meanwhile, or the network may
  /// be another one.
  Future<void> lookAgain() => _last = _last.then((_) async {
    if (!ref.mounted || _host == null) return;
    final addresses = await _homeAddresses();
    final host = _host;
    if (!ref.mounted || host == null) return;
    state = state._with(addresses: addresses);
    if (state.fault != null) _said = _announce(host);
  });

  Future<void> _close() async {
    final host = _host;
    _host = null;
    state = const RemoteHostState();
    await host?.close();
    await _said.timeout(_patience, onTimeout: () {});
    if (!ref.mounted) return;
    try {
      await ref.read(nearbyProvider).withdraw();
    } on NearbyFault {
      // Then it had said nothing either.
    }
  }

  /// Shows digits, as their page opens, and takes them away as it closes.
  void showDigits({required bool isOpen}) {
    if (_isPairing == isOpen) return;
    _isPairing = isOpen;
    isOpen ? _host?.startPairing() : _host?.stopPairing();
  }

  /// Other digits, after too many were wrong.
  void newDigits() {
    if (_isPairing) _host?.startPairing();
  }

  /// Takes a phone off the list, and ends what it has open.
  Future<void> forget(String phoneId) async {
    final change = ref
        .read(pairingsStoreProvider.notifier)
        .change((now) => now.withoutPhone(phoneId));
    _host?.drop(phoneId);
    await change;
  }

  void _digitsChanged() {
    final host = _host;
    if (host == null || !ref.mounted) return;
    state = state._with(digits: () => host.digits, isSpent: host.isSpent);
  }

  Future<void> _steer(String phoneId, SealedLine line) async {
    _lines[line] = phoneId;
    _linesChanged();
    final isTv = ref.read(deviceFactsProvider).isTv;
    final steering = RemoteSteering(
      line: line,
      name: state.name,
      isTv: isTv,
      films: ref.read(runningFilmProvider),
      navigator: ref.read(appNavigatorProvider),
      app: ref.read(remoteAppProvider),
      sound: isTv ? ref.read(tvSoundProvider) : null,
      lineOf: _lineOf,
      pictureOf: _pictureOf,
      onNamed: (name) => unawaited(_named(phoneId, name)),
    );
    try {
      await steering.run();
    } on Object catch (error) {
      talker.warning('Remote: a line failed (${error.runtimeType})');
    } finally {
      _lines.remove(line);
      _host?.ended(line);
      if (ref.mounted) _linesChanged();
    }
  }

  void _linesChanged() => state = state._with(connected: {..._lines.values});

  Future<void> _named(String phoneId, String name) async {
    final pairings = await ref.read(pairingsStoreProvider.future);
    final phone = pairings.phones
        .where((phone) => phone.id == phoneId)
        .firstOrNull;
    if (phone == null || phone.name == name || !ref.mounted) return;
    await ref
        .read(pairingsStoreProvider.notifier)
        .change(
          (now) => now.phones.any((phone) => phone.id == phoneId)
              ? now.withPhone(phone.named(name))
              : now,
        );
  }

  String _lineOf(Episode episode) {
    final l10n = textsIn(ref.read(appLocaleProvider));
    return [
      if (episode.hasNumber)
        l10n.playerSeasonEpisode(episode.season, episode.episode),
      if (episode.name.isNotEmpty) episode.name,
    ].join(' · ');
  }

  Future<Uint8List?> _pictureOf(MultimediaItem item) async {
    final url = ref
        .read(artworkUrlResolverProvider)
        .resolve(
          item.backdropImageUrl,
          kind: ArtworkKind.card,
          physicalWidth: 780,
        );
    if (url.isEmpty) return null;
    final file = await ref
        .read(skyImageCacheManagerProvider)
        .getSingleFile(url, headers: item.headers ?? const {});
    if (await file.length() > PictureNews.most) return null;
    return file.readAsBytes();
  }
}

/// The TV's own volume.
@Riverpod(keepAlive: true)
TvSound tvSound(Ref ref) => const DeviceTvSound();

/// This device's addresses in home networks, the likeliest first.
Future<List<String>> _homeAddresses() async {
  try {
    final networks = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
    );
    return homeAddressesOf([
      for (final network in networks)
        for (final address in network.addresses)
          (network: network.name, address: address),
    ]);
  } on SocketException {
    return const [];
  }
}

final class _Phones implements PairedPhones {
  const _Phones(this._ref);
  final Ref _ref;

  @override
  Uint8List? keyOf(String phoneId) => _ref.mounted
      ? _ref
            .read(pairingsStoreProvider)
            .value
            ?.phones
            .where((phone) => phone.id == phoneId)
            .firstOrNull
            ?.key
      : null;

  @override
  Future<void> keep(String phoneId, Uint8List key) => _ref
      .read(pairingsStoreProvider.notifier)
      .change((now) => now.withPhone(PairedPhone(id: phoneId, key: key)));
}
