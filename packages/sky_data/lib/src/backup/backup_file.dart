/// The backup file as such: what its bytes are, how a password seals it, and
/// what can be wrong with one that somebody picks. What stands in it is for
/// others to know; here it is a text of bytes and a few words about it.
///
/// ```text
/// SkyStream backup 1\n
/// {"about": {…}, "seal": {…}}\n
/// the body: gzip, and with a password that sealed
/// SHA-256 of all of the above (32 bytes)
/// ```
///
/// The first two lines can be read without the password, so that the page can
/// say what the file is. They are part of what is sealed: a changed one doesn't
/// open. The sum at the end tells a file that was cut short from a wrong
/// password.
///
/// All of this is work for an isolate: the hash of the password is slow on
/// purpose.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:meta/meta.dart';
import 'package:pointycastle/export.dart'
    show
        AEADParameters,
        ChaCha20Poly1305,
        ChaCha7539Engine,
        KeyParameter,
        Poly1305;

import '../sealing/slow_hash.dart';

/// What is wrong with a file that was picked as a backup.
enum BackupFault {
  /// It is something else.
  notABackup,

  /// A later version of the app wrote it.
  newer,

  /// It is one, but not whole.
  damaged,

  /// It is far larger than any backup.
  tooLarge,

  /// It is sealed, and no password was given.
  needsPassword,

  /// It is sealed with another password.
  wrongPassword,
}

/// Why a backup can't be read. It never holds anything of the file.
final class BackupFileException implements Exception {
  const BackupFileException(this.fault);

  final BackupFault fault;

  @override
  String toString() => 'BackupFileException(${fault.name})';
}

/// The most a file may have, and what its body may grow to as it is unpacked: a
/// file from somewhere else must not fill the memory of a TV.
const int kBackupMostBytes = 32 << 20;
const int kBackupMostUnpacked = 96 << 20;

/// How the password becomes a key: Argon2id. The numbers stand in the file, so
/// that a later version may raise them and still open what this one wrote.
@visibleForTesting
const int kBackupHashMemoryKiB = 32 * 1024;
@visibleForTesting
const int kBackupHashPasses = 3;

/// The most that a file may ask of this device for its password: four times what
/// this version asks. A weak TV is slow at that already.
const int _mostMemoryKiB = 64 * 1024;
const int _mostPasses = 6;

const String _mark = 'SkyStream backup ';
const int _version = 1;
const int _mostHeader = 64 << 10;
const int _sumLength = 32;
const int _newline = 0x0A;

/// The bytes of a backup with [body], and [about] it what may be read without a
/// password. With a [password] the body is sealed.
///
/// Fails with [BackupFault.tooLarge] for more than [BackupFile.parse] and
/// [BackupFile.open] would take back.
Uint8List writeBackupFile({
  required Map<String, Object?> about,
  required List<int> body,
  String? password,
  @visibleForTesting Random? random,
}) {
  if (body.length > kBackupMostUnpacked) {
    throw const BackupFileException(BackupFault.tooLarge);
  }
  final packed = gzip.encode(body);
  final _Seal? seal;
  if (password == null) {
    seal = null;
  } else {
    if (password.isEmpty) {
      throw ArgumentError('an empty password seals nothing');
    }
    seal = _Seal(
      salt: randomBytes(16, random: random),
      nonce: randomBytes(12, random: random),
      memoryKiB: kBackupHashMemoryKiB,
      passes: kBackupHashPasses,
    );
  }
  final head = utf8.encode(
    '$_mark$_version\n'
    '${jsonEncode({'about': about, if (seal != null) 'seal': seal.toJson()})}\n',
  );
  if (head.length > _mostHeader) throw ArgumentError('too much about the file');
  final all = BytesBuilder(copy: false)
    ..add(head)
    ..add(seal == null ? packed : seal.close(packed, password!, head));
  final whole = all.takeBytes();
  if (whole.length + _sumLength > kBackupMostBytes) {
    throw const BackupFileException(BackupFault.tooLarge);
  }
  return (BytesBuilder(copy: false)
        ..add(whole)
        ..add(sha256.convert(whole).bytes))
      .takeBytes();
}

/// A file that is a backup, whole and of a version that this app knows.
final class BackupFile {
  BackupFile._(this.about, this._seal, this._head, this._body);

  /// Reads [bytes], or says in a [BackupFileException] what is wrong with them.
  factory BackupFile.parse(Uint8List bytes) {
    final mark = ascii.encode(_mark);
    if (!_startsWith(bytes, mark)) {
      throw const BackupFileException(BackupFault.notABackup);
    }
    if (bytes.length > kBackupMostBytes) {
      throw const BackupFileException(BackupFault.tooLarge);
    }
    final firstEnd = _lineEnd(bytes, mark.length);
    final version = firstEnd == null
        ? null
        : int.tryParse(String.fromCharCodes(bytes, mark.length, firstEnd));
    if (version == null || version < 1) {
      throw const BackupFileException(BackupFault.damaged);
    }
    // Before the sum: a later version may end its file in another way.
    if (version > _version) {
      throw const BackupFileException(BackupFault.newer);
    }
    final headEnd = _lineEnd(bytes, firstEnd! + 1);
    final bodyEnd = bytes.length - _sumLength;
    if (headEnd == null || headEnd >= bodyEnd) {
      throw const BackupFileException(BackupFault.damaged);
    }
    final sum = sha256.convert(Uint8List.sublistView(bytes, 0, bodyEnd)).bytes;
    if (!sameBytes(sum, Uint8List.sublistView(bytes, bodyEnd))) {
      throw const BackupFileException(BackupFault.damaged);
    }
    Object? json;
    try {
      json = jsonDecode(
        utf8.decode(Uint8List.sublistView(bytes, firstEnd + 1, headEnd)),
      );
    } on FormatException {
      // Not what this app writes, though the sum is right.
    }
    if (json case {'about': final Map<String, Object?> about}) {
      final seal = json['seal'];
      return BackupFile._(
        about,
        seal == null ? null : _Seal.fromJson(seal),
        Uint8List.sublistView(bytes, 0, headEnd + 1),
        Uint8List.sublistView(bytes, headEnd + 1, bodyEnd),
      );
    }
    throw const BackupFileException(BackupFault.damaged);
  }

  /// What the file says of itself without a password. It may come from anybody:
  /// nothing in it is certain before [open] has read the body.
  final Map<String, Object?> about;

  final _Seal? _seal;
  final Uint8List _head;
  final Uint8List _body;

  /// Whether it takes a password to open it.
  bool get isSealed => _seal != null;

  /// The body as it was given to [writeBackupFile].
  Uint8List open({String? password}) {
    final seal = _seal;
    if (seal == null) return _unpacked(_body);
    if (password == null || password.isEmpty) {
      throw const BackupFileException(BackupFault.needsPassword);
    }
    return _unpacked(seal.open(_body, password, _head));
  }
}

/// How a body is sealed: ChaCha20-Poly1305 (RFC 8439) with a key of its own for
/// every file, out of the password and a salt.
///
/// Not AES-GCM: in plain Dart that takes 18 times as long, which a TV would
/// show.
final class _Seal {
  const _Seal({
    required this.salt,
    required this.nonce,
    required this.memoryKiB,
    required this.passes,
  });

  factory _Seal.fromJson(Object json) {
    if (json case {
      'cipher': final String cipher,
      'hash': final String hash,
      'salt': final String salt,
      'nonce': final String nonce,
      'memory': final int memoryKiB,
      'passes': final int passes,
    }) {
      if (cipher != _cipher || hash != _hash) {
        throw const BackupFileException(BackupFault.newer);
      }
      final Uint8List saltBytes;
      final Uint8List nonceBytes;
      try {
        saltBytes = base64.decode(salt);
        nonceBytes = base64.decode(nonce);
      } on FormatException {
        throw const BackupFileException(BackupFault.damaged);
      }
      if (saltBytes.length == 16 &&
          nonceBytes.length == 12 &&
          memoryKiB >= 8 &&
          memoryKiB <= _mostMemoryKiB &&
          passes >= 1 &&
          passes <= _mostPasses) {
        return _Seal(
          salt: saltBytes,
          nonce: nonceBytes,
          memoryKiB: memoryKiB,
          passes: passes,
        );
      }
    }
    throw const BackupFileException(BackupFault.damaged);
  }

  static const String _cipher = 'chacha20-poly1305';
  static const String _hash = 'argon2id';
  static const int _tagLength = 16;

  final Uint8List salt;
  final Uint8List nonce;
  final int memoryKiB;
  final int passes;

  Map<String, Object?> toJson() => {
    'cipher': _cipher,
    'hash': _hash,
    'salt': base64.encode(salt),
    'nonce': base64.encode(nonce),
    'memory': memoryKiB,
    'passes': passes,
  };

  Uint8List close(List<int> plain, String password, Uint8List head) =>
      _run(true, Uint8List.fromList(plain), password, head);

  Uint8List open(Uint8List sealed, String password, Uint8List head) {
    if (sealed.length < _tagLength) {
      throw const BackupFileException(BackupFault.damaged);
    }
    return _run(false, sealed, password, head);
  }

  Uint8List _run(
    bool closing,
    Uint8List input,
    String password,
    Uint8List head,
  ) {
    final cipher = ChaCha20Poly1305(ChaCha7539Engine(), Poly1305())
      ..init(
        closing,
        AEADParameters(
          KeyParameter(
            slowHash(
              password,
              salt: salt,
              memoryKiB: memoryKiB,
              passes: passes,
            ),
          ),
          _tagLength * 8,
          nonce,
          head,
        ),
      );
    final out = Uint8List(cipher.getOutputSize(input.length));
    final written = cipher.processBytes(input, 0, input.length, out, 0);
    final int last;
    try {
      last = cipher.doFinal(out, written);
    } on ArgumentError {
      // How the package says that the seal is another one.
      throw const BackupFileException(BackupFault.wrongPassword);
    }
    return Uint8List.sublistView(out, 0, written + last);
  }
}

bool _startsWith(Uint8List bytes, List<int> start) {
  if (bytes.length < start.length) return false;
  for (var i = 0; i < start.length; i++) {
    if (bytes[i] != start[i]) return false;
  }
  return true;
}

/// Where the line that begins at [from] ends, if it does within what a header
/// may have.
int? _lineEnd(Uint8List bytes, int from) {
  final end = min(bytes.length, _mostHeader);
  for (var i = from; i < end; i++) {
    if (bytes[i] == _newline) return i;
  }
  return null;
}

Uint8List _unpacked(Uint8List packed) {
  final out = _Bounded(kBackupMostUnpacked);
  try {
    gzip.decoder.startChunkedConversion(out)
      ..add(packed)
      ..close();
  } on FormatException {
    throw const BackupFileException(BackupFault.damaged);
  }
  return out.bytes.takeBytes();
}

/// Takes what is unpacked, piece by piece, and stops at [most].
final class _Bounded extends ByteConversionSink {
  _Bounded(this.most);

  final int most;
  final BytesBuilder bytes = BytesBuilder(copy: false);

  @override
  void add(List<int> chunk) {
    if (bytes.length + chunk.length > most) {
      throw const BackupFileException(BackupFault.tooLarge);
    }
    bytes.add(chunk);
  }

  @override
  void close() {}
}
