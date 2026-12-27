import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:skystream/features/remote/data/pairing_exchange.dart';
import 'package:skystream/features/remote/data/remote_opening.dart';
import 'package:skystream/features/remote/data/remote_wire.dart';
import 'package:skystream/features/remote/domain/home_address.dart';

/// The port a device listens on, where it is free: so a phone finds the device
/// where it was, also on a network that carries no Bonjour.
const int kRemotePort = 47816;

/// The phones that a device let in for good, by the key each has.
abstract interface class PairedPhones {
  Uint8List? keyOf(String phoneId);

  Future<void> keep(String phoneId, Uint8List key);
}

/// The open port of a TV or a computer that a phone may steer.
///
/// It stands only while the person has it switched on. It answers the home
/// network alone ([isAtHome]), and does nothing for anybody before a pairing
/// or a paired phone's key. A pairing takes six digits, which stand only while
/// their page is open ([startPairing]).
///
/// Each pairing that is begun is a try, and they are counted for each address by
/// itself, so that a stranger on the network uses up only its own: after five of
/// one address there are other digits, and after three times five it is turned
/// away until the page is opened again, or somebody there asks for other digits.
/// All of them together have [triesOfAll], for a stranger with many addresses;
/// then there are no digits until the same.
final class RemoteHost {
  RemoteHost({
    required this.id,
    this.name = '',
    required this._phones,
    required this._onLine,
    this._onDigits,
    this._wait = kOpeningWait,
    this._from = _addressOf,
  });

  /// Of this installation, as it is announced (`NearbyHost.id`).
  final String id;

  /// What it is called, for a phone that has only its address.
  final String name;
  final PairedPhones _phones;
  final void Function(String phoneId, SealedLine line) _onLine;

  /// Told of each change of [digits].
  final void Function()? _onDigits;
  final Duration _wait;

  /// Where a connection comes from: a test has one address alone.
  final InternetAddress Function(Socket socket) _from;
  static InternetAddress _addressOf(Socket socket) => socket.remoteAddress;

  /// After so many tries of one address there are other digits, so many it has in
  /// all, and so many all addresses have together. A guess is one of a million.
  static const triesPerDigits = 5;
  static const triesOfOne = 3 * triesPerDigits;
  static const triesOfAll = 3 * triesOfOne;

  /// So many may be on their way in at once, so many of them from one address,
  /// and so many phones may steer.
  static const _mostOpening = 16;
  static const _mostOfOne = 2;
  static const _mostLines = 4;

  ServerSocket? _server;

  /// Who is on the way in, each with the address it came from.
  final Map<RemoteWire, String> _opening = {};
  final Map<SealedLine, String> _lines = {};

  /// The digits that pair now, or null while there are none.
  String? get digits => _digits;
  String? _digits;

  /// Whether too many were wrong: an address is turned away, or all are, and then
  /// the [digits] have gone.
  bool get isSpent => _isSpent;
  bool _isSpent = false;

  PairingSecret? _secret;

  /// How many tries each address has had since the page was opened, and who of them
  /// is pairing now.
  Map<String, int> _tries = {};
  final Set<String> _pairing = {};

  /// Listens; the port it got.
  Future<int> open({int port = kRemotePort}) async {
    await close();
    ServerSocket server;
    try {
      server = await ServerSocket.bind(InternetAddress.anyIPv4, port);
    } on SocketException {
      server = await ServerSocket.bind(InternetAddress.anyIPv4, 0);
    }
    _server = server
      ..listen((socket) => unawaited(_letIn(socket)), onError: (Object _) {});
    return server.port;
  }

  /// Listens no more, and lets nobody stay.
  Future<void> close() async {
    stopPairing();
    final server = _server;
    _server = null;
    for (final wire in [..._opening.keys]) {
      wire.close();
    }
    for (final line in [..._lines.keys]) {
      line.close();
    }
    await server?.close();
  }

  /// Shows digits, as their page opens.
  void startPairing() {
    _tries = {};
    _isSpent = false;
    _newDigits();
  }

  /// Takes the digits away, as their page closes.
  void stopPairing() {
    _secret = null;
    if (_digits == null) return;
    _digits = null;
    _onDigits?.call();
  }

  /// Ends what the phone [phoneId] has open: it was taken off the list. Its place
  /// is free at once.
  void drop(String phoneId) {
    for (final MapEntry(key: line, value: id) in [..._lines.entries]) {
      if (id != phoneId) continue;
      _lines.remove(line);
      line.close();
    }
  }

  /// The line of a phone has ended.
  void ended(SealedLine line) => _lines.remove(line);

  void _newDigits() {
    final digits = _random.nextInt(1000000).toString().padLeft(6, '0');
    // Before anybody can ask, so that nobody can take its time.
    _secret = PairingSecret.of(digits, hostId: id);
    _digits = digits;
    _onDigits?.call();
  }

  static final Random _random = Random.secure();

  Future<void> _letIn(Socket socket) async {
    final RemoteWire wire;
    try {
      final from = _from(socket);
      if (_server == null ||
          !isAtHome(from) ||
          _opening.length >= _mostOpening ||
          _opening.values.where((one) => one == from.address).length >=
              _mostOfOne) {
        return socket.destroy();
      }
      wire = RemoteWire(socket);
      _opening[wire] = from.address;
    } on Object {
      // It was gone again before anybody looked, as after a scan of the ports.
      return socket.destroy();
    }
    try {
      final isStanding = await _open(wire, _opening[wire]!);
      if (!isStanding) wire.close();
    } on Object {
      wire.close();
    } finally {
      _opening.remove(wire);
    }
  }

  /// Hears what the other side wants: who this is, a pairing and a line, which
  /// may follow each other; whether a line stands. It comes [from] an address.
  Future<bool> _open(RemoteWire wire, String from) async {
    for (var round = 0; round < 3; round++) {
      final asked = await wire.nextOpen(
        // Later the phone may have a pairing to write down first.
        within: round == 0 ? _atMost(kFirstWordWait) : _wait,
      );
      if (asked == null) return false;
      if (asked['v'] != kRemoteVersion) {
        wire.sendOpen({'no': RemoteRefusal.version.name});
        return false;
      }
      if (asked['want'] == 'who') {
        // What it says to its whole network by Bonjour.
        wire.sendOpen({'id': id, 'name': name});
        continue;
      }
      final phoneId = asked['id'];
      if (phoneId is! String || phoneId.isEmpty || phoneId.length > 64) {
        return false;
      }
      switch (asked['want']) {
        case 'pair':
          if (!await _pair(wire, from, phoneId, bytesOf(asked['point']))) {
            return false;
          }
        case 'line':
          return _line(wire, phoneId, bytesOf(asked['nonce']));
        default:
          return false;
      }
    }
    return false;
  }

  Duration _atMost(Duration wait) => wait < _wait ? wait : _wait;

  Future<bool> _pair(
    RemoteWire wire,
    String from,
    String phoneId,
    Uint8List? point,
  ) async {
    bool refuse(RemoteRefusal why) {
      wire.sendOpen({'no': why.name});
      return false;
    }

    final secret = _secret;
    final tries = _tries;
    final had = tries[from] ?? 0;
    // Together they may have begun as many as there are, before one has ended.
    if (secret == null || had >= triesOfOne || _allOf(tries) >= triesOfAll) {
      return refuse(RemoteRefusal.closed);
    }
    if (!_pairing.add(from)) return refuse(RemoteRefusal.busy);
    // A try from here on, whatever comes of it: who goes away has had it too.
    tries[from] = had + 1;
    var isPaired = false;
    try {
      final exchange = PairingExchange(
        secret: secret,
        isPhone: false,
        phoneId: phoneId,
        hostId: id,
      );
      final agreed = point == null ? null : exchange.agree(point);
      if (agreed == null) return false;
      wire.sendOpen({'point': base64Encode(exchange.point)});
      final answer = await wire.nextOpen(within: _atMost(kProofWait));
      final proof = bytesOf(answer?['proof']);
      if (proof == null) return false;
      // The page may have been closed meanwhile, and opened again, or somebody
      // else's tries have brought other digits to it.
      if (!identical(_secret, secret)) {
        final isSamePage = _secret != null && identical(_tries, tries);
        return refuse(isSamePage ? RemoteRefusal.digits : RemoteRefusal.closed);
      }
      if (!agreed.isConfirmedBy(proof)) return refuse(RemoteRefusal.digits);
      isPaired = true;
      // Digits pair one phone: from here on they are no other's, who had them
      // right too.
      _tries.remove(from);
      _newDigits();
      await _phones.keep(phoneId, keyToKeep(agreed.key));
      wire.sendOpen({'proof': base64Encode(agreed.own)});
      return true;
    } finally {
      _pairing.remove(from);
      // The page may have been closed meanwhile, and opened again.
      if (!isPaired && identical(_tries, tries) && _secret != null) {
        _afterWrong(from, of: secret);
      }
    }
  }

  /// What a try of the address [from] that came to nothing, with the digits [of] a
  /// secret, leaves behind.
  void _afterWrong(String from, {required PairingSecret of}) {
    if (_allOf(_tries) >= triesOfAll) {
      _isSpent = true;
      return stopPairing();
    }
    final had = _tries[from]!;
    if (had >= triesOfOne) {
      // It is turned away from now on, and leaves the digits to the others.
      _isSpent = true;
      _onDigits?.call();
    } else if (identical(_secret, of) && had % triesPerDigits == 0) {
      _newDigits();
    }
  }

  static int _allOf(Map<String, int> tries) =>
      tries.values.fold(0, (sum, one) => sum + one);

  Future<bool> _line(RemoteWire wire, String phoneId, Uint8List? nonce) async {
    if (nonce == null || nonce.length != kNonceLength) return false;
    final key = _phones.keyOf(phoneId);
    if (key == null) {
      wire.sendOpen({'no': RemoteRefusal.unknown.name});
      return false;
    }
    final own = randomBytes(kNonceLength);
    final proofs = LineProofs(
      key: key,
      phoneId: phoneId,
      hostId: id,
      phoneNonce: nonce,
      hostNonce: own,
    );
    wire.sendOpen({
      'nonce': base64Encode(own),
      'proof': base64Encode(proofs.ofHost),
    });
    final answer = await wire.nextOpen(within: _wait);
    final proof = bytesOf(answer?['proof']);
    if (proof == null || !sameBytes(proof, proofs.ofPhone)) return false;
    // Taken off the list, or switched off, while it was on its way in.
    if (_server == null ||
        !sameBytes(_phones.keyOf(phoneId) ?? const [], key)) {
      return false;
    }
    final line = SealedLine(
      wire: wire,
      key: key,
      phoneNonce: nonce,
      hostNonce: own,
      isPhone: false,
    );
    // A phone that comes back takes the place of its own line that is dying.
    drop(phoneId);
    if (_lines.length >= _mostLines) {
      line.send({'no': RemoteRefusal.busy.name});
      return false;
    }
    line.send(const {'in': true});
    _lines[line] = phoneId;
    _onLine(phoneId, line);
    return true;
  }
}
