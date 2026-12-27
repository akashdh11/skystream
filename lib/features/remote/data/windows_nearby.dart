import 'dart:async';
import 'dart:ffi';
import 'dart:io' show Platform;

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:skystream/features/remote/data/announcing_nearby.dart';
import 'package:skystream/features/remote/domain/nearby.dart';

/// Windows' own calls for services on the home network.
abstract interface class WindowsServices {
  /// Announces the service called [instance] on this computer, [host]. Ends once
  /// Windows has taken it.
  Future<TakeBack> register({
    required String instance,
    required String host,
    required int port,
    required Map<String, String> text,
  });
}

/// [Nearby] on Windows, which has Bonjour of its own since Windows 10.
final class WindowsNearby extends AnnouncingNearby {
  WindowsNearby({
    @visibleForTesting this._open = _DnsApi.new,
    @visibleForTesting String? host,
  }) : _host = host;

  final WindowsServices Function() _open;
  final String? _host;
  late final WindowsServices _services = _open();

  @override
  Future<TakeBack> say({
    required String name,
    required String id,
    required int port,
  }) => _services.register(
    // A dot in the name would end it there.
    instance:
        '${name.replaceAllMapped(RegExp(r'[.\\]'), (sign) => '\\${sign[0]}')}'
        '.$kRemoteService.local',
    host: '${_host ?? Platform.localHostname}.local',
    port: port,
    text: {kRemoteServiceId: id},
  );
}

/// A call of Windows that came to nothing.
final class WindowsServicesFailed implements Exception {
  const WindowsServicesFailed(this.status);

  /// Windows' number for it. Null: it never said.
  final int? status;

  @override
  String toString() => 'WindowsServicesFailed($status)';
}

final class _DnsApi implements WindowsServices {
  _DnsApi() : _library = DynamicLibrary.open('dnsapi.dll');

  final DynamicLibrary _library;

  late final _construct = _library
      .lookupFunction<
        Pointer<Void> Function(
          Pointer<Utf16>,
          Pointer<Utf16>,
          Pointer<Void>,
          Pointer<Void>,
          Uint16,
          Uint16,
          Uint16,
          Uint32,
          Pointer<Pointer<Utf16>>,
          Pointer<Pointer<Utf16>>,
        ),
        Pointer<Void> Function(
          Pointer<Utf16>,
          Pointer<Utf16>,
          Pointer<Void>,
          Pointer<Void>,
          int,
          int,
          int,
          int,
          Pointer<Pointer<Utf16>>,
          Pointer<Pointer<Utf16>>,
        )
      >('DnsServiceConstructInstance');
  late final _free = _library
      .lookupFunction<
        Void Function(Pointer<Void>),
        void Function(Pointer<Void>)
      >('DnsServiceFreeInstance');
  late final _register = _library
      .lookupFunction<
        Uint32 Function(Pointer<_Request>, Pointer<Void>),
        int Function(Pointer<_Request>, Pointer<Void>)
      >('DnsServiceRegister');
  late final _deregister = _library
      .lookupFunction<
        Uint32 Function(Pointer<_Request>, Pointer<Void>),
        int Function(Pointer<_Request>, Pointer<Void>)
      >('DnsServiceDeRegister');

  /// `DNS_REQUEST_PENDING`: the answer comes by the callback.
  static const _pending = 9506;
  static const _limit = Duration(seconds: 10);

  @override
  Future<TakeBack> register({
    required String instance,
    required String host,
    required int port,
    required Map<String, String> text,
  }) async {
    final service = using((arena) {
      Pointer<Pointer<Utf16>> list(Iterable<String> texts) {
        final list = arena<Pointer<Utf16>>(texts.length);
        for (final (i, text) in texts.indexed) {
          list[i] = text.toNativeUtf16(allocator: arena);
        }
        return list;
      }

      // Without an address Windows takes this computer's own, on each network.
      return _construct(
        instance.toNativeUtf16(allocator: arena),
        host.toNativeUtf16(allocator: arena),
        nullptr,
        nullptr,
        port,
        0,
        0,
        text.length,
        list(text.keys),
        list(text.values),
      );
    });
    if (service == nullptr) throw const WindowsServicesFailed(null);

    var answer = Completer<int>();
    final onDone = NativeCallable<_OnDone>.listener((
      int status,
      Pointer<Void> _,
      Pointer<Void> what,
    ) {
      if (what != nullptr) _free(what);
      if (!answer.isCompleted) answer.complete(status);
    });
    final request = calloc<_Request>()
      ..ref.version = 1
      ..ref.service = service
      ..ref.onDone = onDone.nativeFunction;
    // Not before Windows is through with it.
    void close() {
      onDone.close();
      calloc.free(request);
      _free(service);
    }

    Future<void> takeBack() async {
      answer = Completer();
      if (_deregister(request, nullptr) != _pending) return close();
      // What Windows never answers for stays in memory.
      await answer.future
          .then((_) => close())
          .timeout(_limit, onTimeout: () {});
    }

    final said = _register(request, nullptr);
    if (said != _pending) {
      close();
      throw WindowsServicesFailed(said);
    }
    final first = answer.future;
    final int status;
    try {
      status = await first.timeout(_limit);
    } on TimeoutException {
      // Nobody waits for it any more, should it still come.
      unawaited(first.then((status) => status == 0 ? takeBack() : close()));
      throw const WindowsServicesFailed(null);
    }
    if (status != 0) {
      close();
      throw WindowsServicesFailed(status);
    }
    return takeBack;
  }
}

/// `DNS_SERVICE_REGISTER_COMPLETE`. It comes on a thread of Windows' own.
typedef _OnDone = Void Function(
  Uint32 status,
  Pointer<Void> context,
  Pointer<Void> service,
);

/// `DNS_SERVICE_REGISTER_REQUEST`.
final class _Request extends Struct {
  @Uint32()
  external int version;

  /// None: on each of them.
  @Uint32()
  external int network;

  external Pointer<Void> service;
  external Pointer<NativeFunction<_OnDone>> onDone;
  external Pointer<Void> context;
  external Pointer<Void> credentials;

  /// Zero: over mDNS.
  @Int32()
  external int overDns;
}
