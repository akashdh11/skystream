import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/common/browse/left_place.dart';
import 'package:skystream/common/browse/shared_title.dart';
import 'package:skystream/common/lifecycle/app_lifecycle_controller.dart'
    show appLifecycleControllerProvider;
import 'package:skystream/common/remote/play_on.dart';
import 'package:skystream/features/remote/application/remote_app.dart';
import 'package:skystream/features/remote/application/remote_pairings_store.dart';
import 'package:skystream/features/remote/application/remote_providers.dart';
import 'package:skystream/features/remote/application/remote_steering.dart'
    show kRemotePing;
import 'package:skystream/features/remote/data/remote_dial.dart';
import 'package:skystream/features/remote/data/remote_opening.dart';
import 'package:skystream/features/remote/data/remote_wire.dart';
import 'package:skystream/features/remote/domain/nearby.dart';
import 'package:skystream/features/remote/domain/remote_message.dart';
import 'package:skystream/features/remote/domain/remote_pairings.dart';

part 'remote_session.g.dart';

/// How the phone and its device stand.
enum RemoteLink {
  /// No line, and none is asked for.
  off,

  /// One is being opened.
  connecting,

  /// It stands.
  on,

  /// It doesn't come. It is tried again while somebody waits for it.
  lost,
}

/// The device that this phone steers, and what it has said.
@immutable
final class RemoteSessionState {
  const RemoteSessionState({
    this.device,
    this.link = RemoteLink.off,
    this.why,
    this.film,
    this.pace = const PaceNews(),
    this.paceAt,
    this.tracks = const TracksNews(),
    this.volume = const VolumeNews.none(),
    this.field = const FieldNews(isOpen: false),
    this.picture,
  });

  final PairedDevice? device;
  final RemoteLink link;

  /// Why it is [RemoteLink.lost].
  final RemoteRefusal? why;

  final RemoteFilm? film;
  final PaceNews pace;

  /// When [pace] came.
  final DateTime? paceAt;
  final TracksNews tracks;
  final VolumeNews volume;
  final FieldNews field;

  /// The file of the film's picture, once all of it is there.
  final Uint8List? picture;

  bool get isOn => link == RemoteLink.on;

  /// Where the film is at this moment: the phone counts on by itself.
  Duration get placeNow {
    final at = paceAt;
    if (at == null || !pace.isMoving) return pace.place;
    final place = pace.place + clock.now().difference(at) * pace.rate;
    final length = film?.length ?? Duration.zero;
    return length > Duration.zero && place > length ? length : place;
  }

  RemoteSessionState _with({
    PairedDevice? device,
    RemoteLink? link,
    RemoteRefusal? why,
    RemoteFilm? Function()? film,
    PaceNews? pace,
    DateTime? paceAt,
    TracksNews? tracks,
    VolumeNews? volume,
    FieldNews? field,
    Uint8List? Function()? picture,
  }) => RemoteSessionState(
    device: device ?? this.device,
    link: link ?? this.link,
    why: link == null ? this.why : why,
    film: film == null ? this.film : film(),
    pace: pace ?? this.pace,
    paceAt: paceAt ?? this.paceAt,
    tracks: tracks ?? this.tracks,
    volume: volume ?? this.volume,
    field: field ?? this.field,
    picture: picture == null ? this.picture : picture(),
  );

  @override
  String toString() => 'RemoteSessionState($link)';
}

/// This phone's line to the device that it steers.
///
/// The line stands while somebody needs it ([hold]): the remote's page, a title
/// that is being sent, or a film that this phone watches ([watchFilm]). It comes
/// back by itself when it is lost, at the device's last address first and then
/// wherever the home network finds it. An app in the background has none.
@Riverpod(keepAlive: true)
class RemoteSession extends _$RemoteSession {
  SealedLine? _line;
  int _holds = 0;
  Timer? _ping;
  Timer? _retry;
  int _tries = 0;

  /// The line being opened, for all who wait for it.
  Future<RemoteRefusal?>? _opening;

  /// What of a picture has come.
  ({int number, Uint8List file, int filled})? _arriving;

  int _played = 0;
  final Map<int, Completer<bool>> _answers = {};

  /// Whether this phone watches what plays there, the line that it holds for that,
  /// and when it lets go of it if nothing does.
  bool _watches = false;
  void Function()? _watched;
  Timer? _watchEnds;

  /// Whether it only asks so far: a device that doesn't answer is left alone.
  bool _onlyAsks = false;

  late ValueListenable<bool> _foreground;

  static const _retries = [
    Duration(seconds: 1),
    Duration(seconds: 2),
    Duration(seconds: 4),
    Duration(seconds: 8),
  ];

  @override
  RemoteSessionState build() {
    _foreground = ref.watch(appLifecycleControllerProvider).foreground;
    _foreground.addListener(_frontChanged);
    ref
      ..onDispose(() {
        _foreground.removeListener(_frontChanged);
        _watchEnds?.cancel();
        _end();
      })
      ..listen(pairingsStoreProvider, (_, pairings) {
        if (pairings.value case final pairings?) _follow(pairings);
      });
    final devices = ref.read(pairingsStoreProvider).value?.devices;
    return RemoteSessionState(device: devices?.firstOrNull);
  }

  /// The device that was used last is the one to steer. One that was taken off
  /// the list is let go of.
  void _follow(RemotePairings pairings) {
    final device = state.device;
    final kept = pairings.devices
        .where((one) => one.id == device?.id)
        .firstOrNull;
    if (kept != null) {
      state = state._with(device: kept);
      return;
    }
    _end();
    state = RemoteSessionState(device: pairings.devices.firstOrNull);
    _filmGone();
    if (_holds > 0) unawaited(_connect());
  }

  /// Keeps the line up until the returned function is called, once.
  void Function() hold() {
    _holds++;
    _tries = 0;
    unawaited(_connect());
    var isHeld = true;
    return () {
      if (!isHeld) return;
      isHeld = false;
      if (--_holds == 0 && ref.mounted) {
        _end();
        state = RemoteSessionState(device: state.device);
      }
    };
  }

  /// Steers [device] from now on.
  void use(PairedDevice device) {
    if (device.id == state.device?.id) {
      if (!state.isOn) again();
      return;
    }
    _end();
    state = RemoteSessionState(device: device);
    _filmGone();
    unawaited(
      ref
          .read(pairingsStoreProvider.notifier)
          .change(
            (now) => now.devices.any((one) => one.id == device.id)
                ? now.withDevice(device)
                : now,
          ),
    );
    if (_holds > 0) unawaited(_connect());
  }

  /// Tries at once, for a press of the person's.
  void again() {
    _tries = 0;
    _retry?.cancel();
    if (_holds == 0) return;
    // One that is tried by itself just now says nothing of it.
    if (!state.isOn) state = state._with(link: RemoteLink.connecting);
    unawaited(_connect());
  }

  /// Says [order] to the device; nothing without a line.
  void send(RemoteOrder order) {
    _line?.send(order.toJson());
    // What the person sets shows at once.
    if (order case VolumeOrder(:final level)) {
      state = state._with(
        volume: VolumeNews(level: level, most: state.volume.most),
      );
    }
  }

  void _frontChanged() {
    if (_foreground.value) {
      if (_holds > 0) again();
      _ask();
    } else {
      _watchNoMore();
      _end();
      state = state._with(link: RemoteLink.off);
    }
  }

  // -- What plays there --------------------------------------------------------

  /// From now on this phone knows what plays on its device, also while the remote
  /// is closed. It asks once now, and once each time the app comes to the front,
  /// and keeps the line for as long as something plays.
  void watchFilm() {
    if (_watches) return;
    _watches = true;
    _ask();
  }

  void _ask() {
    if (_watched != null || !_foreground.value) return;
    _onlyAsks = true;
    _watchFor(ref.read(watchTimesProvider).asks);
  }

  /// Holds the line until a film has come and gone, or none came for [atMost].
  void _watchFor(Duration atMost) {
    if (!_watches) return;
    _watchEnds?.cancel();
    if (state.film == null) _watchEnds = Timer(atMost, _watchNoMore);
    _watched ??= hold();
  }

  /// A film plays there, or is on its way: the line stands for it.
  void _watchOn() {
    _onlyAsks = false;
    _watchFor(ref.read(watchTimesProvider).withoutFilm);
  }

  /// None plays there, or nobody knows: the next one may come in a moment.
  void _filmGone() {
    if (_watched == null || (_watchEnds?.isActive ?? false)) return;
    _watchFor(ref.read(watchTimesProvider).withoutFilm);
  }

  void _watchNoMore() {
    _watchEnds?.cancel();
    _onlyAsks = false;
    final letGo = _watched;
    _watched = null;
    letGo?.call();
  }

  // -- The line ----------------------------------------------------------------

  /// Opens the line if there is none; null once it stands, or why not. While
  /// one that didn't come is tried again by itself, it goes on saying why.
  Future<RemoteRefusal?> _connect() =>
      _opening ??= _open().whenComplete(() => _opening = null);

  Future<RemoteRefusal?> _open() async {
    if (_line != null) return null;
    final read = await ref.read(pairingsStoreProvider.future);
    if (!ref.mounted) return RemoteRefusal.unreachable;
    // While a change is being told, the store's future still has the list from
    // before it, and with it a device that was just taken off.
    final pairings = ref.read(pairingsStoreProvider).value ?? read;
    final device = state.device ?? pairings.devices.firstOrNull;
    if (device == null) {
      if (_onlyAsks) _watchNoMore();
      return RemoteRefusal.unknown;
    }
    state = state.link == RemoteLink.lost
        ? state._with(device: device)
        : state._with(device: device, link: RemoteLink.connecting);
    final dial = ref.read(remoteDialProvider);
    Future<(SealedLine?, RemoteRefusal?)> at(String address, int port) =>
        dialPaired(
          dial,
          address: address,
          port: port,
          phoneId: pairings.id,
          hostId: device.id,
          key: device.key,
        );
    var (line, why) = await at(device.address, device.port);
    var where = (device.address, device.port);
    // Its address may be another one today, or another device's.
    if (line == null && ref.mounted) {
      final found = await _find(device.id);
      if (found != null && (found.address, found.port) != where) {
        where = (found.address, found.port);
        (line, why) = await at(found.address, found.port);
      }
    }
    // Another device was picked meanwhile, or nobody waits any more.
    if (!ref.mounted || state.device?.id != device.id || _holds == 0) {
      line?.close();
      return RemoteRefusal.unreachable;
    }
    if (line == null) {
      state = state._with(link: RemoteLink.lost, why: why);
      if (_onlyAsks) _watchNoMore();
      if (why != RemoteRefusal.unknown && why != RemoteRefusal.version) {
        _tryLater();
      }
      return why;
    }
    _stands(line, device.at(where.$1, where.$2));
    return null;
  }

  /// Where the home network has the device [id] now, or null.
  Future<NearbyHost?> _find(String id) async {
    final found = Completer<NearbyHost?>();
    final looking = ref
        .read(nearbyProvider)
        .find()
        .listen(
          (hosts) {
            final host = hosts.where((host) => host.id == id).firstOrNull;
            if (host != null && !found.isCompleted) found.complete(host);
          },
          onError: (Object _) {
            if (!found.isCompleted) found.complete(null);
          },
        );
    final late = Timer(const Duration(seconds: 4), () {
      if (!found.isCompleted) found.complete(null);
    });
    final host = await found.future;
    late.cancel();
    unawaited(looking.cancel());
    return host;
  }

  void _tryLater() {
    if (_holds == 0) return;
    _retry?.cancel();
    final wait = _retries[_tries.clamp(0, _retries.length - 1)];
    _tries++;
    _retry = Timer(wait, () => unawaited(_connect()));
  }

  /// [line] stands, to [device].
  void _stands(SealedLine line, PairedDevice device) {
    _line = line;
    _tries = 0;
    state = RemoteSessionState(device: device, link: RemoteLink.on);
    unawaited(_hear(line));
    unawaited(
      ref.read(ownNameProvider.future).then((name) {
        line.send(HelloOrder(name: name).toJson());
      }),
    );
    _ping = Timer.periodic(
      kRemotePing,
      (_) => line.send(const PingOrder().toJson()),
    );
  }

  Future<void> _hear(SealedLine line) async {
    while (true) {
      // A device says a word to each ping.
      final json = await line.next(within: kRemotePing * 2.4);
      if (!ref.mounted || !identical(line, _line)) return;
      if (json == null) break;
      if (RemoteNews.fromJson(json) case final news?) _heard(news);
    }
    _end();
    state = RemoteSessionState(
      device: state.device,
      link: RemoteLink.connecting,
    );
    _filmGone();
    _tryLater();
  }

  /// Lets go of the line, if there is one, without another.
  void _end() {
    _retry?.cancel();
    _ping?.cancel();
    _line?.close();
    _line = null;
    _arriving = null;
    for (final answer in [..._answers.values]) {
      if (!answer.isCompleted) answer.complete(false);
    }
    _answers.clear();
  }

  void _heard(RemoteNews news) {
    switch (news) {
      case HelloNews(:final name, :final isTv):
        final device = state.device!;
        final called = device.called(name ?? device.name, isTv: isTv);
        state = state._with(device: called);
        // Where it was reached, and first in the list.
        unawaited(
          ref
              .read(pairingsStoreProvider.notifier)
              .change(
                (now) => now.devices.any((one) => one.id == called.id)
                    ? now.withDevice(called)
                    : now,
              ),
        );
      case PongNews():
        break;
      case FilmNews(:final film):
        final isSame = film != null && film.picture == state.film?.picture;
        state = state._with(
          film: () => film,
          picture: isSame ? null : () => null,
        );
        film == null ? _filmGone() : _watchOn();
      case PaceNews():
        state = state._with(pace: news, paceAt: clock.now());
      case TracksNews():
        state = state._with(tracks: news);
      case VolumeNews():
        state = state._with(volume: news);
      case FieldNews():
        state = state._with(field: news);
      case PictureNews():
        _take(news);
      case PlayNews(:final number, :final isTaken):
        _answers.remove(number)?.complete(isTaken);
    }
  }

  /// Puts a picture together. Its pieces come one after the other.
  void _take(PictureNews piece) {
    final PictureNews(:number, :at, :of, :bytes) = piece;
    if (number != state.film?.picture || of < 1 || of > PictureNews.most) {
      return;
    }
    if (at == 0) {
      _arriving = (number: number, file: Uint8List(of), filled: 0);
    }
    final arriving = _arriving;
    if (arriving == null ||
        arriving.number != number ||
        arriving.filled != at ||
        at + bytes.length > arriving.file.length) {
      _arriving = null;
      return;
    }
    arriving.file.setAll(at, bytes);
    final filled = at + bytes.length;
    if (filled < arriving.file.length) {
      _arriving = (number: number, file: arriving.file, filled: filled);
      return;
    }
    _arriving = null;
    state = state._with(picture: () => arriving.file);
  }

  // -- Another device ----------------------------------------------------------

  /// Connects this phone to [host] for good, by the [digits] on its screen, and
  /// steers it from now on; null once that is done, or why not.
  Future<RemoteRefusal?> pair(
    NearbyHost host,
    String digits, {
    List<String> alsoAt = const [],
  }) async {
    final pairings = await ref.read(pairingsStoreProvider.future);
    if (!ref.mounted) return RemoteRefusal.unreachable;
    final dial = ref.read(remoteDialProvider);
    final exchange = pairingWith(host.id, phoneId: pairings.id, digits: digits);
    final (address, wire) = await dialFirst(dial, {
      host.address,
      ...alsoAt,
    }, host.port);
    if (wire == null) return RemoteRefusal.unreachable;
    final (key, refusal) = await pairAsPhone(
      wire,
      exchange,
      phoneId: pairings.id,
    );
    if (key == null || !ref.mounted) {
      wire.close();
      return refusal ?? RemoteRefusal.unreachable;
    }
    final device = PairedDevice(
      id: host.id,
      name: host.name,
      address: address,
      port: host.port,
      key: key,
    );
    _end();
    state = RemoteSessionState(device: device);
    await ref
        .read(pairingsStoreProvider.notifier)
        .change((now) => now.withDevice(device));
    final (line, _) = await openAsPhone(
      wire,
      phoneId: pairings.id,
      hostId: host.id,
      key: key,
    );
    // The line can wait for the remote's page, the pairing is done.
    if (line == null || !ref.mounted || _holds == 0) {
      wire.close();
    } else {
      _stands(line, device);
    }
    return null;
  }

  /// Whose device is at [address], for somebody who types one; null for none.
  Future<NearbyHost?> hostAt(String address, int port) async {
    final (_, wire) = await dialFirst(ref.read(remoteDialProvider), {
      address,
    }, port);
    if (wire == null) return null;
    final who = await askWho(wire);
    wire.close();
    return who == null
        ? null
        : NearbyHost(
            id: who.id,
            name: who.name ?? address,
            address: address,
            port: port,
          );
  }

  /// Takes [device] off this phone's list.
  Future<void> forget(PairedDevice device) => ref
      .read(pairingsStoreProvider.notifier)
      .change((now) => now.withoutDevice(device.id));

  // -- A title -----------------------------------------------------------------

  /// How long a device has to take a title.
  static const _patience = Duration(seconds: 10);

  /// Has the device play [title], from where it was [left] here.
  Future<PlayOnResult> play(SharedTitle title, {LeftPlace? left}) async {
    final number = ++_played;
    final letGo = hold();
    try {
      final why = await _connect().timeout(
        _patience,
        onTimeout: () => RemoteRefusal.unreachable,
      );
      if (why == RemoteRefusal.unknown || why == RemoteRefusal.version) {
        return PlayOnResult.refused;
      }
      final line = _line;
      if (why != null || line == null) return PlayOnResult.notReached;
      final answer = _answers[number] = Completer();
      final now = clock.now().millisecondsSinceEpoch;
      line.send(
        PlayOrder(
          number,
          title,
          left: left == null
              ? null
              : PlaceLeft(
                  left.place,
                  ago: Duration(milliseconds: now - left.atMs),
                ),
        ).toJson(),
      );
      final isTaken = await answer.future.timeout(
        _patience,
        onTimeout: () => false,
      );
      if (isTaken) {
        // It looks for the title first, which takes longer than this waits.
        _watchOn();
        return PlayOnResult.sent;
      }
      return identical(line, _line)
          ? PlayOnResult.refused
          : PlayOnResult.notReached;
    } finally {
      _answers.remove(number);
      letGo();
    }
  }
}

/// How long a device has to say that something plays, once it is asked, and how long
/// the line stays without a film: after one has ended, or while the device looks for
/// the one that it was sent.
@Riverpod(keepAlive: true)
({Duration asks, Duration withoutFilm}) watchTimes(Ref ref) => (
  asks: const Duration(seconds: 10),
  withoutFilm: const Duration(minutes: 1),
);

/// The way to a device.
@Riverpod(keepAlive: true)
RemoteDial remoteDial(Ref ref) => const HomeDial();

/// "Play on …" to the device that this phone steers, or null while there is none
/// (`playOnProvider`).
@Riverpod(keepAlive: true)
PlayOn? remotePlayOn(Ref ref) {
  final device = ref.watch(remoteSessionProvider.select((now) => now.device));
  return device == null
      ? null
      : _RemotePlayOn(
          device.name,
          ref.read(remoteSessionProvider.notifier),
          ref.read(remoteAppProvider),
        );
}

final class _RemotePlayOn implements PlayOn {
  const _RemotePlayOn(this.deviceName, this._session, this._app);

  @override
  final String deviceName;
  final RemoteSession _session;
  final RemoteApp _app;

  @override
  Future<PlayOnResult> play(SharedTitle title, {LeftPlace? left}) =>
      _session.play(title, left: left);

  @override
  void openRemote() => _app.openRemote();
}

/// The film's place on the device now: with each word that comes of it, and each
/// second while it moves. Its clock runs only while somebody shows it.
@riverpod
class RemotePlace extends _$RemotePlace {
  @override
  Duration build() {
    final now = ref.watch(remoteSessionProvider);
    if (now.pace.isMoving) {
      final tick = Timer.periodic(
        const Duration(seconds: 1),
        (_) => state = now.placeNow,
      );
      ref.onDispose(tick.cancel);
    }
    return now.placeNow;
  }
}
