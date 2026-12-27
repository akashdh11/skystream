// What a layer really shows, read from the layer itself: the engine isn't asked.
//
// Both kinds of layer hand out their picture only while they stand still. While
// they run, there is the clock that they show their pictures by. AetherEngine's
// two routes and mpv all draw into one of the two, so this is the same for all,
// but for mpv's clock: it goes by the time of the device, not by the film's.
import 'dart:ffi';

import 'package:flutter_test/flutter_test.dart';

typedef _Id = Pointer<Void>;

final class _Time extends Struct {
  @Int64()
  external int value;
  @Int32()
  external int scale;
  @Uint32()
  external int flags;
  @Int64()
  external int epoch;
}

final _process = DynamicLibrary.process();

final _malloc = _process
    .lookupFunction<
      Pointer<Uint8> Function(Size),
      Pointer<Uint8> Function(int)
    >('malloc');
final _class = _process
    .lookupFunction<_Id Function(Pointer<Uint8>), _Id Function(Pointer<Uint8>)>(
      'objc_getClass',
    );
final _selector = _process
    .lookupFunction<_Id Function(Pointer<Uint8>), _Id Function(Pointer<Uint8>)>(
      'sel_registerName',
    );
final _ask = _process
    .lookupFunction<_Id Function(_Id, _Id), _Id Function(_Id, _Id)>(
      'objc_msgSend',
    );
final _askAt = _process
    .lookupFunction<_Id Function(_Id, _Id, Long), _Id Function(_Id, _Id, int)>(
      'objc_msgSend',
    );
final _askCount = _process
    .lookupFunction<Long Function(_Id, _Id), int Function(_Id, _Id)>(
      'objc_msgSend',
    );
final _askWhether = _process
    .lookupFunction<Bool Function(_Id, _Id, _Id), bool Function(_Id, _Id, _Id)>(
      'objc_msgSend',
    );
final _release = _process
    .lookupFunction<Void Function(_Id), void Function(_Id)>('CFRelease');
final _formatOf = _process
    .lookupFunction<Uint32 Function(_Id), int Function(_Id)>(
      'CVPixelBufferGetPixelFormatType',
    );
final _lock = _process
    .lookupFunction<Int32 Function(_Id, Uint64), int Function(_Id, int)>(
      'CVPixelBufferLockBaseAddress',
    );
final _unlock = _process
    .lookupFunction<Int32 Function(_Id, Uint64), int Function(_Id, int)>(
      'CVPixelBufferUnlockBaseAddress',
    );
final _plane = _process
    .lookupFunction<
      Pointer<Uint8> Function(_Id, Size),
      Pointer<Uint8> Function(_Id, int)
    >('CVPixelBufferGetBaseAddressOfPlane');
final _rowBytes = _process
    .lookupFunction<Size Function(_Id, Size), int Function(_Id, int)>(
      'CVPixelBufferGetBytesPerRowOfPlane',
    );
final _width = _process.lookupFunction<Size Function(_Id), int Function(_Id)>(
  'CVPixelBufferGetWidth',
);
final _height = _process.lookupFunction<Size Function(_Id), int Function(_Id)>(
  'CVPixelBufferGetHeight',
);
final _create = _process
    .lookupFunction<
      Int32 Function(_Id, Size, Size, Uint32, _Id, Pointer<_Id>),
      int Function(_Id, int, int, int, _Id, Pointer<_Id>)
    >('CVPixelBufferCreate');
final _createTransfer = _process
    .lookupFunction<
      Int32 Function(_Id, Pointer<_Id>),
      int Function(_Id, Pointer<_Id>)
    >('VTPixelTransferSessionCreate');
final _transfer = _process
    .lookupFunction<Int32 Function(_Id, _Id, _Id), int Function(_Id, _Id, _Id)>(
      'VTPixelTransferSessionTransferImage',
    );
final _timeOf = _process
    .lookupFunction<_Time Function(_Id), _Time Function(_Id)>(
      'CMTimebaseGetTime',
    );
final _rateOf = _process
    .lookupFunction<Double Function(_Id), double Function(_Id)>(
      'CMTimebaseGetRate',
    );
final _isMain = _process.lookupFunction<Int32 Function(), int Function()>(
  'pthread_main_np',
);

Pointer<Uint8> _text(String text) {
  final bytes = _malloc(text.length + 1);
  for (final (i, unit) in text.codeUnits.indexed) {
    bytes[i] = unit;
  }
  bytes[text.length] = 0;
  return bytes;
}

final _selectors = <String, _Id>{};
_Id _named(String name) => _selectors[name] ??= _selector(_text(name));

_Id _get(_Id object, String name) =>
    object == nullptr ? nullptr : _ask(object, _named(name));

Iterable<_Id> _each(_Id array) sync* {
  if (array == nullptr) return;
  for (var i = 0; i < _askCount(array, _named('count')); i++) {
    yield _askAt(array, _named('objectAtIndex:'), i);
  }
}

final _playerLayer = _class(_text('AVPlayerLayer'));
final _sampleLayer = _class(_text('AVSampleBufferDisplayLayer'));

bool _isA(_Id object, _Id type) =>
    _askWhether(object, _named('isKindOfClass:'), type);

/// Every layer of ours that shows a film, the uppermost last.
Iterable<_Id> _films() {
  expect(_isMain(), 1, reason: 'layers belong to the main thread');
  final onMac = _class(_text('NSApplication'));
  final app = _get(
    onMac == nullptr ? _class(_text('UIApplication')) : onMac,
    'sharedApplication',
  );
  Iterable<_Id> within(_Id layer) sync* {
    if (layer == nullptr) return;
    if (_isA(layer, _playerLayer) || _isA(layer, _sampleLayer)) yield layer;
    yield* _each(_get(layer, 'sublayers')).expand(within);
  }

  return [
    for (final window in _each(_get(app, 'windows')))
      ...within(
        _get(onMac == nullptr ? window : _get(window, 'contentView'), 'layer'),
      ),
  ];
}

abstract final class Eye {
  /// The number in the picture that stands on the screen: see
  /// `tool/party/mkparty.sh`. Null while it runs, and where none is shown.
  static int? number() {
    for (final layer in _films().toList().reversed) {
      final picture = _get(
        _isA(layer, _playerLayer) ? layer : _get(layer, 'sampleBufferRenderer'),
        'copyDisplayedPixelBuffer',
      );
      if (picture == nullptr) continue;
      try {
        if (_numberIn(picture) case final number?) return number;
      } finally {
        _release(picture);
      }
    }
    return null;
  }

  /// '420v': brightness first, a byte for each point.
  static const _plain = 0x34323076;

  /// Where the hardware decodes, a picture comes packed.
  static int? _numberIn(_Id picture) {
    if (_formatOf(picture) == _plain) return _numberInPlain(picture);
    final made = _malloc(sizeOf<_Id>()).cast<_Id>();
    int check(int error) =>
        error == 0 ? error : fail('A picture could not be unpacked: $error.');
    check(
      _create(
        nullptr,
        _width(picture),
        _height(picture),
        _plain,
        nullptr,
        made,
      ),
    );
    final plain = made.value;
    check(_createTransfer(nullptr, made));
    final session = made.value;
    try {
      check(_transfer(session, picture, plain));
      return _numberInPlain(plain);
    } finally {
      _release(session);
      _release(plain);
    }
  }

  static int? _numberInPlain(_Id picture) {
    const readOnly = 1;
    if (_lock(picture, readOnly) != 0) return null;
    try {
      final (width, height) = (_width(picture), _height(picture));
      final row =
          _plane(picture, 0) + _rowBytes(picture, 0) * (height * 17 ~/ 18);
      bool isWhite(int block) => row[(2 * block + 1) * width ~/ 32] > 128;
      if (!isWhite(0) || isWhite(1)) return null;
      return [
        for (var bit = 0; bit < 14; bit++)
          if (isWhite(bit + 2)) 1 << bit,
      ].fold<int>(0, (sum, it) => sum + it);
    } finally {
      _unlock(picture, readOnly);
    }
  }

  /// The clock that the uppermost picture is shown by: its place in the film, and
  /// its speed, which is 0 while it stands.
  static ({Duration place, double rate})? clock() {
    for (final layer in _films().toList().reversed) {
      final base = _get(
        _isA(layer, _playerLayer)
            ? _get(_get(layer, 'player'), 'currentItem')
            : layer,
        'timebase',
      );
      if (base == nullptr) continue;
      final time = _timeOf(base);
      if (time.flags & 1 == 0 || time.scale == 0) continue;
      return (
        place: Duration(microseconds: time.value * 1000000 ~/ time.scale),
        rate: _rateOf(base),
      );
    }
    return null;
  }
}
