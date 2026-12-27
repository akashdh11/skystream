import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;
import 'package:intl/intl.dart' show Bidi;
import 'package:nightfall/nightfall.dart' show NfFaceLook;
import 'package:sky_core/sky_core.dart' show PlayerLaunch;
import 'package:skystream/common/browse/saved_title_target.dart'
    show SavedTitle, savedTitleTarget;
import 'package:skystream/common/browse/shared_title.dart';
import 'package:skystream/common/l10n/own_direction.dart'
    show keptInOwnDirection;
import 'package:skystream/common/playback/film_party.dart'
    show FilmParty, filmPartyProvider;
import 'package:skystream/common/playback/running_film.dart';
import 'package:skystream/common/playback/title_party.dart' show TitleParty;
import 'package:skystream/common/playback/window_party.dart';
import 'package:skystream/features/party/application/party_course.dart'
    show OwnFilm;
import 'package:skystream/features/party/application/party_glance.dart';
import 'package:skystream/features/party/application/party_me.dart';
import 'package:skystream/features/party/application/party_session.dart';
import 'package:skystream/features/party/domain/party_line.dart';
import 'package:skystream/features/party/domain/party_room.dart';
import 'package:skystream/features/party/presentation/party_over.dart';
import 'package:skystream/features/party/presentation/party_panel.dart';
import 'package:skystream/features/party/presentation/party_people.dart'
    show copyPartyCode;
import 'package:skystream/features/party/presentation/party_sheet.dart';
import 'package:skystream/features/party/presentation/party_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The app's watch party for the player, or null where the app has no server for
/// one. Whoever makes it ends it with [dispose].
AppParty? appPartyOf(Ref ref) {
  if (!ref.watch(partyOfferedProvider)) return null;
  final party = AppParty(ref);
  ref.onDispose(party.dispose);
  return party;
}

/// The same party for the film's own window.
WindowParty? windowPartyOf(Ref ref) => switch (ref.watch(filmPartyProvider)) {
  final AppParty party => party,
  _ => null,
};

/// The same for a title's page.
TitleParty? titlePartyOf(Ref ref) =>
    ref.watch(partyOfferedProvider) ? AppTitleParty(ref) : null;

/// What the player has of the party: its panel, and what stands over the film, as
/// widgets for the app's own window and as plain values for the film's.
final class AppParty extends ChangeNotifier implements FilmParty, WindowParty {
  AppParty(this._ref) {
    _ref
      ..listen(
        partySessionProvider,
        (_, now) => _glance.heard(now?.now),
        fireImmediately: true,
      )
      ..listen(partyNoticesProvider, (_, notice) {
        if (notice != null) _glance.refused(notice.why);
      });
    _glance.addListener(notifyListeners);
  }

  final Ref _ref;
  final PartyGlance _glance = PartyGlance();

  @override
  bool isFor(FilmNow film) => !film.isLive;

  @override
  bool get isOn => _glance.isOn;

  @override
  Widget panel(
    BuildContext context,
    RunningFilm film, {
    required VoidCallback close,
  }) => PartyPanel(onClose: close, onStart: (me) => _begin(film, me));

  @override
  Widget? messages(BuildContext context, RunningFilm film) {
    final now = _ref.read(partySessionProvider)?.now;
    final chats = _glance.chats;
    return now == null || chats.isEmpty
        ? null
        : PartyMessages(now: now, chats: chats);
  }

  @override
  Widget? sign(BuildContext context, RunningFilm film) {
    final now = _ref.read(partySessionProvider)?.now;
    final sign = _glance.sign;
    return now == null || sign == null
        ? null
        : PartySignPill(now: now, sign: sign);
  }

  PartySession get _session => _ref.read(partySessionProvider.notifier);

  void _begin(RunningFilm film, PartyPerson me) {
    final now = film.now.value;
    if (_ref.read(partySessionProvider)?.state.isOver ?? false) {
      _session.leave();
    }
    _session.begin(
      OwnFilm(
        SharedTitle.of(
          savedTitleTarget(SavedTitle.ofItem(now.item)),
          now.item,
          episode: now.episode,
        ),
      ),
      me: me,
      at: film.place,
      plays: film.pace.value.plays,
    );
  }

  // The film's own window.

  @override
  PartyGlimpse glimpse(AppLocalizations l10n) {
    final now = _ref.read(partySessionProvider)?.now;
    if (now == null) return const PartyGlimpse();
    final sign = _glance.sign;
    return PartyGlimpse(
      sign: sign == null
          ? null
          : partySignOf(l10n, now, sign, own: (name) => _own(l10n, name)),
      signFace: switch (sign) {
        SignWaits(:final first, count: 1) => _lookOf(now, first),
        _ => null,
      },
      chats: [for (final chat in _glance.chats) _saidOf(l10n, now, chat)],
    );
  }

  @override
  PartyBoard board(AppLocalizations l10n) {
    final going = _ref.read(partySessionProvider);
    final ownName = _ref.read(partyMeProvider)?.name ?? '';
    if (going == null) {
      return PartyBoard(stand: PartyStand.none, ownName: ownName);
    }
    final now = going.now;
    final room = going.room;
    if (now.link == PartyLink.ended) {
      return PartyBoard(
        stand: PartyStand.none,
        word: partyEndOf(l10n, now.end!, wasIn: room != null),
        ownName: ownName,
      );
    }
    return PartyBoard(
      stand: room == null
          ? PartyStand.coming
          : now.link == PartyLink.there
          ? PartyStand.there
          : PartyStand.lost,
      word: room == null
          ? l10n.partyConnecting
          : now.link == PartyLink.there
          ? null
          : l10n.partyAgain,
      code: room == null ? null : going.shownCode,
      people: [
        for (final member in room?.members ?? const <PartyMember>[])
          (
            name: member.id == room!.you
                ? l10n.partyYou(_nameOf(l10n, now, member.id))
                : _nameOf(l10n, now, member.id),
            state: partyStateOf(l10n, room, member),
            face: _lookOf(now, member.id),
            isHost: member.id == room.host,
          ),
      ],
      chats: [for (final chat in now.chats) _saidOf(l10n, now, chat)],
      everyone: room != null && room.isHost ? room.everyone : null,
    );
  }

  /// A name in its own direction, as it stands in a sentence of the app's.
  static String _nameOf(AppLocalizations l10n, PartyNow now, String id) =>
      _own(l10n, partyNameOf(l10n, now, id));

  static String _own(AppLocalizations l10n, String name) => keptInOwnDirection(
    name,
    page: Bidi.isRtlLanguage(l10n.localeName)
        ? TextDirection.rtl
        : TextDirection.ltr,
  );

  static PartyLook _lookOf(PartyNow now, String id) {
    final NfFaceLook(:ground, :ink) = partyFaceOf(now, id);
    return (ground: ground, ink: ink);
  }

  static PartySaid _saidOf(
    AppLocalizations l10n,
    PartyNow now,
    PartyChat chat,
  ) {
    final name = _nameOf(l10n, now, chat.from);
    final isMine = chat.from == now.room?.you;
    return (
      number: chat.number,
      name: chat.isPause ? null : name,
      text: chat.isPause ? partyPauseOf(l10n, name, isMine: isMine) : chat.text,
      face: _lookOf(now, chat.from),
      isMine: isMine,
    );
  }

  @override
  void begin(RunningFilm film, {required String name}) =>
      _begin(film, _ref.read(partyMeProvider.notifier).take(name));

  @override
  String write(String text) => _session.write(text);

  @override
  String get draft => _session.draft;

  @override
  set draft(String text) => _session.draft = text;

  @override
  Future<bool> copyCode() async {
    final going = _ref.read(partySessionProvider);
    return going != null && await copyPartyCode(going);
  }

  @override
  void letEveryone({required bool pause}) => _session.letEveryone(pause: pause);

  @override
  void leave() => _session.leave();

  @override
  void dispose() {
    _glance.dispose();
    super.dispose();
  }
}

/// The way into it from a title's page.
final class AppTitleParty implements TitleParty {
  const AppTitleParty(this._ref);

  final Ref _ref;

  @override
  bool get isOn {
    final going = _ref.read(partySessionProvider);
    return going != null && !going.state.isOver;
  }

  @override
  Future<void> open(
    BuildContext context, {
    SharedTitle? title,
    PlayerLaunch? launch,
  }) => showParty(
    context,
    film: title == null ? null : OwnFilm(title, launch: launch),
  );
}
