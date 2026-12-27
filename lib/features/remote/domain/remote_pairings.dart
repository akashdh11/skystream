import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

/// A phone that may steer this device.
@immutable
final class PairedPhone {
  const PairedPhone({required this.id, this.name, required this.key});

  final String id;

  /// What it calls itself. Null until it has had a line.
  final String? name;

  /// Of its pairing. It is never shown, logged or sent.
  final Uint8List key;

  PairedPhone named(String name) => PairedPhone(id: id, name: name, key: key);

  @override
  String toString() => 'PairedPhone';
}

/// A TV or a computer that this phone may steer.
@immutable
final class PairedDevice {
  const PairedDevice({
    required this.id,
    required this.name,
    this.isTv = false,
    required this.address,
    required this.port,
    required this.key,
  });

  final String id;
  final String name;

  /// A TV, or a computer.
  final bool isTv;

  /// Where it was last.
  final String address;
  final int port;

  /// Of its pairing. It is never shown, logged or sent.
  final Uint8List key;

  PairedDevice at(String address, int port) => PairedDevice(
    id: id,
    name: name,
    isTv: isTv,
    address: address,
    port: port,
    key: key,
  );

  PairedDevice called(String name, {required bool isTv}) => PairedDevice(
    id: id,
    name: name,
    isTv: isTv,
    address: address,
    port: port,
    key: key,
  );

  @override
  String toString() => 'PairedDevice';
}

/// What this installation keeps of the phone remote: what it is known by, the
/// phones that may steer it, and the devices that it may steer, the one that was
/// used last first.
@immutable
final class RemotePairings {
  const RemotePairings({
    required this.id,
    this.phones = const [],
    this.devices = const [],
  });

  /// Nothing is paired yet.
  factory RemotePairings.fresh() => RemotePairings(id: _newId());

  final String id;
  final List<PairedPhone> phones;
  final List<PairedDevice> devices;

  /// So many are kept of either: with one more, the oldest goes.
  static const int most = 12;

  static String _newId() {
    final random = Random.secure();
    return [
      for (var i = 0; i < 16; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
  }

  RemotePairings withPhone(PairedPhone phone) => RemotePairings(
    id: id,
    phones: _first(phone, phones, (one) => one.id),
    devices: devices,
  );

  RemotePairings withoutPhone(String phoneId) => RemotePairings(
    id: id,
    phones: [
      for (final phone in phones)
        if (phone.id != phoneId) phone,
    ],
    devices: devices,
  );

  RemotePairings withDevice(PairedDevice device) => RemotePairings(
    id: id,
    phones: phones,
    devices: _first(device, devices, (one) => one.id),
  );

  RemotePairings withoutDevice(String deviceId) => RemotePairings(
    id: id,
    phones: phones,
    devices: [
      for (final device in devices)
        if (device.id != deviceId) device,
    ],
  );

  static List<T> _first<T>(T one, List<T> all, String Function(T) idOf) => [
    one,
    ...all.where((other) => idOf(other) != idOf(one)).take(most - 1),
  ];

  /// As it lies in the secure store.
  String encode() => jsonEncode({
    'id': id,
    'phones': [
      for (final phone in phones)
        {'id': phone.id, 'name': ?phone.name, 'key': base64Encode(phone.key)},
    ],
    'devices': [
      for (final device in devices)
        {
          'id': device.id,
          'name': device.name,
          'tv': device.isTv,
          'address': device.address,
          'port': device.port,
          'key': base64Encode(device.key),
        },
    ],
  });

  /// What [encode] wrote, or null where [text] is something else.
  static RemotePairings? decode(String? text) {
    if (text == null) return null;
    try {
      if (jsonDecode(text) case {
        'id': final String id,
        'phones': final List<Object?> phones,
        'devices': final List<Object?> devices,
      }) {
        return RemotePairings(
          id: id,
          phones: [
            for (final phone in phones)
              if (phone case {'id': final String id, 'key': final String key})
                PairedPhone(
                  id: id,
                  name: switch (phone['name']) {
                    final String name => name,
                    _ => null,
                  },
                  key: base64Decode(key),
                ),
          ],
          devices: [
            for (final device in devices)
              if (device case {
                'id': final String id,
                'name': final String name,
                'tv': final bool isTv,
                'address': final String address,
                'port': final int port,
                'key': final String key,
              })
                PairedDevice(
                  id: id,
                  name: name,
                  isTv: isTv,
                  address: address,
                  port: port,
                  key: base64Decode(key),
                ),
          ],
        );
      }
    } on FormatException {
      // Nothing of ours.
    }
    return null;
  }

  @override
  String toString() =>
      'RemotePairings(${phones.length} phones, ${devices.length} devices)';
}
