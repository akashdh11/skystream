import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart'
    show TargetPlatform, ValueListenable, defaultTargetPlatform, immutable;
import 'package:flutter/widgets.dart' show StringCharacters;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show PlayerLaunch, ProviderTitle;
import 'package:sky_data/seal.dart' show kPartyCodeLetters, newCode, showCode;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_net/sky_net.dart' show ServerAddress;
import 'package:skystream/common/browse/shared_title.dart';
import 'package:skystream/common/extensions/shared_title_finder.dart'
    show FoundTitle, sharedTitleFinderProvider;
import 'package:skystream/common/lifecycle/app_lifecycle_controller.dart'
    show appLifecycleControllerProvider;
import 'package:skystream/common/navigation/player_up_provider.dart'
    show playerUpProvider;
import 'package:skystream/common/playback/player_gate.dart'
    show playerGateProvider;
import 'package:skystream/common/playback/running_film.dart';
import 'package:skystream/common/sync/server_in_use.dart'
    show serverInUseProvider, skyStreamServerProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/party/application/party_course.dart';
import 'package:skystream/features/party/application/party_driver.dart';
import 'package:skystream/features/party/data/own_party_server.dart';
import 'package:skystream/features/party/domain/party_invitation.dart';
import 'package:skystream/features/party/domain/party_line.dart';
import 'package:skystream/features/party/domain/party_room.dart';
import 'package:skystream/features/party/domain/party_server.dart';
import 'package:skystream/features/title/title.dart' show providerLaunchOf;

part 'party_session.g.dart';

/// The party that runs, as the app shows it.
@immutable
final class PartyGoing {
  const PartyGoing(this.code, this.state, {required this.isMine, this.server});

  /// What the others type to come in. It is the party's key as well: it stands on
  /// the screen, and in no log, no place and no semantics id.
  final String code;
  final PartyState state;

  /// Whether this device made it.
  final bool isMine;

  /// The server that it is on, where that isn't SkyStream's.
  final ServerAddress? server;

  /// What the others need where the code alone doesn't say which server it is on.
  PartyInvitation? get invitation => switch (server) {
    final server? => PartyInvitation(code, server),
    null => null,
  };

  /// The code as people read it to each other: "M4K7 PX2Q".
  String get shownCode => showCode(code);

  PartyNow get now => state.now;
  PartyRoom? get room => state.room;

  /// Not its code.
  @override
  String toString() => 'PartyGoing(${now.link.name}, ${state.own.name})';
}

/// Whether the app offers parties: where it has a server for them, and while one
/// runs that an invitation has led to.
@Riverpod(keepAlive: true)
bool partyOffered(Ref ref) =>
    ref.watch(serverInUseProvider.select((server) => server != null)) ||
    ref.watch(partySessionProvider.select((going) => going != null));

/// What the party watches, found in one of the viewer's extensions.
final class FoundFilm extends OwnFilm {
  const FoundFilm(super.title, this.found, {super.launch});

  final FoundTitle found;
}

/// What the viewer pressed and couldn't have, for a moment on the screen.
typedef PartyNotice = ({PartyRefusal why, int number});

/// The app's watch party: null while there is none, and then nothing of it runs, no
/// connection, no timer, and nobody who listens.
@Riverpod(keepAlive: true)
class PartySession extends _$PartySession {
  PartyCourse? _course;
  CallScope? _scope;
  _Sight? _sight;

  /// The way into the room of a code. Working it out takes a weak TV seconds, so the
  /// next try with the same code uses it again, until the viewer leaves. It is the way
  /// to one server alone.
  ({String code, ServerAddress? server, Future<PartyDoor> door})? _door;

  // ignore: riverpod_lint/avoid_public_notifier_properties
  /// What the viewer has written and not sent. The panel closes with the film, by a
  /// tap beside it and with the way to who is here, and nobody types a thing twice.
  ///
  /// The panel reads it once as it opens. In the state, each letter would tell
  /// everybody who follows the party.
  String draft = '';

  /// Counts the parties: an answer that comes late for one of before is dropped.
  int _turn = 0;
  int _notices = 0;

  @override
  PartyGoing? build() {
    ref.onDispose(_drop);
    return null;
  }

  /// Begins a party that watches [film], or shows it to the one that runs, where
  /// this device may choose.
  void begin(
    OwnFilm film, {
    required PartyPerson me,
    Duration at = Duration.zero,
    bool plays = false,
  }) {
    if (_course case final course? when !course.state.isOver) {
      if (course.state.room?.mayLead ?? false) {
        course.pick(film, at: at, plays: plays);
      }
      return;
    }
    unawaited(
      _come(
        newCode(kPartyCodeLetters),
        me: me,
        first: (course) => course.pick(film, at: at, plays: plays),
        // Somebody else has the code, which practically never happens.
        more: 3,
      ),
    );
  }

  /// Comes into the party of [code], as `readCode` gives it: [at] the server that its
  /// invitation names, for this party alone, or else at the one that this device
  /// uses. Whoever names one that isn't this device's or SkyStream's has asked the
  /// viewer before.
  void join(String code, {required PartyPerson me, ServerAddress? at}) =>
      unawaited(_come(code, me: me, at: at));

  /// What the viewer does in the party that runs. Without one nothing happens.
  void playTogether() => _course?.playTogether();

  /// Opens the film again that the viewer has closed.
  void comeBack() => _course?.comeBack();

  /// Has the party watch [film] instead.
  void pick(OwnFilm film) => _course?.pick(film);

  /// Whether everybody may pause.
  void letEveryone({required bool pause}) =>
      _course?.line.letEveryone(pause: pause);

  /// Writes as much of [text] as fits into one message, and gives back what is left
  /// of it: all, where nothing went out.
  String write(String text) {
    var fits = 0;
    // A letter can be several units, and none is cut through.
    for (final letter in text.characters) {
      if (fits + letter.length > PartyLine.mostLetters) break;
      fits += letter.length;
    }
    final isSent = _course?.line.write(text.substring(0, fits)) ?? false;
    return isSent ? text.substring(fits) : text;
  }

  /// Leaves it, or puts away the word that it is over.
  void leave() {
    _drop();
    _door = null;
    state = null;
  }

  Future<void> _come(
    String code, {
    required PartyPerson me,
    ServerAddress? at,
    void Function(PartyCourse course)? first,
    int more = 0,
  }) async {
    _drop();
    final turn = ++_turn;
    final isMine = first != null;
    // Told once: a party stays where it is when this device takes another server.
    final there = at ?? ref.read(serverInUseProvider);
    final server = there == ref.read(skyStreamServerProvider) ? null : there;
    state = PartyGoing(
      code,
      const PartyState(),
      isMine: isMine,
      server: server,
    );
    final PartyDoor door;
    try {
      door = await _doorOf(code, there);
    } on Object catch (error) {
      talker.warning('Watch party: no key could be made', error);
      if (turn != _turn) return;
      state = PartyGoing(
        code,
        const PartyState(
          now: PartyNow(link: PartyLink.ended, end: PartyEnd.closed),
        ),
        isMine: isMine,
        server: server,
      );
      return;
    }
    if (turn != _turn) return;
    final scope = _scope = CallScope();
    final films = ref.read(runningFilmProvider);
    late final PartyCourse course;
    course = _course = PartyCourse(
      lineOf: (onNow) => PartyLine(
        connect: door.connect,
        seal: door.seal,
        pass: PartyPass.make(isHost: isMine),
        me: me,
        makes: isMine,
        onNow: onNow,
        onNo: (no) => course.refused(no),
      ),
      films: films,
      playerUp: ref.read(playerUpProvider),
      find: (title, {required until}) => _find(title, until, scope),
      play: (launch) => _play(launch, scope),
      onChange: (now) {
        if (turn != _turn) return;
        if (now.now.end == PartyEnd.taken && more > 0) {
          unawaited(
            _come(
              newCode(kPartyCodeLetters),
              me: me,
              at: there,
              first: first,
              more: more - 1,
            ),
          );
          return;
        }
        state = PartyGoing(code, now, isMine: isMine, server: server);
      },
      onRefused: (why) => ref.read(partyNoticesProvider.notifier).say((
        why: why,
        number: ++_notices,
      )),
    );
    _sight = _Sight(
      isInFront: ref.read(appLifecycleControllerProvider).foreground,
      films: films,
      isHeld: () => course.hasFilmStand,
      onChange: (isShown) => course.isShown = isShown,
    );
    first?.call(course);
    course.begin();
  }

  Future<PartyDoor> _doorOf(String code, ServerAddress? server) async {
    if (_door case (code: final last, server: final where, :final door)
        when last == code && where == server) {
      return door;
    }
    final door = ref.read(partyServerProvider).doorOf(code, at: server);
    _door = (code: code, server: server, door: door);
    try {
      return await door;
    } on Object {
      // One that failed is no answer for the next try.
      if (_door?.door == door) _door = null;
      rethrow;
    }
  }

  Future<OwnFilm?> _find(
    SharedTitle title,
    Future<void> until,
    CallScope scope,
  ) async {
    final search = CallScope(parent: scope);
    unawaited(until.whenComplete(search.cancel));
    try {
      final found = await ref
          .read(sharedTitleFinderProvider)
          .find(title, under: search);
      if (found == null) return null;
      return FoundFilm(
        title,
        found,
        // An add-on's sources are the viewer's to choose from, and so is whether a
        // title for adults opens.
        launch: found.target is ProviderTitle && found.opensByItself
            ? providerLaunchOf(found.request)
            : null,
      );
    } on Object catch (error, trace) {
      talker.handle(error, trace, 'Watch party: the search ended');
      return null;
    } finally {
      search.cancel();
    }
  }

  Future<void> _play(PlayerLaunch launch, CallScope scope) async {
    try {
      await ref
          .read(playerGateProvider)
          .open(
            (by: 'Watch party', what: 'its film'),
            page: scope,
            prepare: (_) => launch,
          );
    } on Object catch (error, trace) {
      talker.handle(error, trace, 'Watch party: the player did not open');
    }
  }

  void _drop() {
    _turn++;
    // It was for these people.
    draft = '';
    _sight?.end();
    _sight = null;
    _scope?.cancel();
    _scope = null;
    final course = _course;
    _course = null;
    course?.leave();
  }
}

/// The app ends. The others in a party hear at once that the viewer has left, or
/// their film would wait for them. It gives the word a moment to get out.
Future<void> leavePartyWithApp(Ref ref) async {
  if (ref.read(partySessionProvider) == null) return;
  ref.read(partySessionProvider.notifier).leave();
  await Future<void>.delayed(const Duration(milliseconds: 150));
}

/// The last thing that the viewer pressed and couldn't have.
@Riverpod(keepAlive: true)
class PartyNotices extends _$PartyNotices {
  @override
  PartyNotice? build() => null;

  void say(PartyNotice notice) => state = notice;
}

/// Whether the viewer can see and hear the film: on a phone and a TV not while the
/// app is out of sight, but for a film that plays on, in a small window or as sound
/// alone. On a computer a hidden window plays on.
final class _Sight {
  _Sight({
    required this.isInFront,
    required this.films,
    required this.isHeld,
    required this.onChange,
  }) {
    if (_isComputer) return;
    isInFront.addListener(_look);
    if (!isInFront.value) _look();
  }

  static bool get _isComputer => switch (defaultTargetPlatform) {
    TargetPlatform.macOS ||
    TargetPlatform.windows ||
    TargetPlatform.linux => true,
    _ => false,
  };

  final ValueListenable<bool> isInFront;
  final ValueListenable<RunningFilm?> films;

  /// Whether the party itself has the film stand.
  final bool Function() isHeld;
  final void Function(bool isShown) onChange;

  RunningFilm? _heard;

  /// Whether the viewer has watched or listened on since the app went out of sight,
  /// and nobody but the party has stopped the film since.
  bool _isAtIt = false;

  void _look() {
    _unhear();
    _isAtIt = false;
    if (isInFront.value) return onChange(true);
    films.addListener(_follow);
    if (films.value == null) return onChange(false);
    _follow();
  }

  /// Follows what is in the player while the app is out of sight. While the party's
  /// next film is on its way there is none, and it stays as it was.
  void _follow() {
    _heard?.pace.removeListener(_tell);
    _heard = films.value;
    _heard?.pace.addListener(_tell);
    if (_heard != null) _tell();
  }

  /// A film that has played on and stands for the others plays again with them. One
  /// that stood as the app went doesn't begin in somebody's pocket.
  void _tell() {
    final FilmPace(:plays, :playsUnseen) = _heard!.pace.value;
    if (plays) {
      _isAtIt |= playsUnseen;
    } else if (!isHeld()) {
      _isAtIt = false;
    }
    onChange(playsUnseen && _isAtIt);
  }

  void _unhear() {
    films.removeListener(_follow);
    _heard?.pace.removeListener(_tell);
    _heard = null;
  }

  void end() {
    _unhear();
    isInFront.removeListener(_look);
  }
}
