// A zip writer for the archive tests (plan 2H-6, Ruling 2H-39): it writes
// what ZipEncoder will not, a central header whose size lies, a zip64 size,
// a data descriptor behind a size of 0, a local name that differs from the
// central one, a host system and attributes of the test's choosing. Every
// archive it writes is synthetic, built by the test that asks for it.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// One entry of a forged zip, its local header, its body, and its central
/// header.
final class ForgedEntry {
  const ForgedEntry(
    this.name, {
    this.data = const [],
    this.deflate = false,
    this.body,
    this.size,
    this.zip64Size,
    this.descriptor,
    this.wideDescriptor = false,
    this.localName,
    this.madeBy = 0x0314,
    this.attributes = 0,
    this.brokenLocal = false,
  });

  /// The name its central header gives it.
  final String name;

  /// What it holds, stored, or deflated when [deflate].
  final List<int> data;

  final bool deflate;

  /// Its body as already deflated, standing in for [data]: an entry far
  /// larger unpacked than the test wants to hold.
  final Uint8List? body;

  /// The uncompressed size its headers declare; [data]'s length unless
  /// given.
  final int? size;

  /// The uncompressed size its central header's zip64 field declares, its
  /// 32-bit field set to 0xFFFFFFFF.
  final int? zip64Size;

  /// With flag bit 3: its headers' uncompressed size is 0, and the data
  /// descriptor after its body declares this.
  final int? descriptor;

  /// Whether that descriptor's sizes are 8 bytes each, as a zip64 field in
  /// its local header says.
  final bool wideDescriptor;

  /// The name its local header gives it, when that differs.
  final String? localName;

  /// Its central header's "version made by": Unix (3) unless given.
  final int madeBy;

  /// Its central header's external attributes.
  final int attributes;

  /// Whether its local header's signature is broken: a decoder that reads
  /// the entry refuses the archive, where the central directory alone reads.
  final bool brokenLocal;
}

/// [megabytes] MiB of zeros, deflated raw, made a MiB at a time.
Uint8List deflatedZeros(int megabytes) {
  final out = BytesBuilder(copy: false);
  final sink = ZLibCodec(raw: true).encoder
      .startChunkedConversion(ByteConversionSink.withCallback(out.add));
  final chunk = Uint8List(1 << 20);
  for (var i = 0; i < megabytes; i++) {
    sink.add(chunk);
  }
  sink.close();
  return out.takeBytes();
}

/// A zip of [entries], in order.
Uint8List forgeZip(List<ForgedEntry> entries) {
  final out = BytesBuilder(copy: false);
  final central = BytesBuilder(copy: false);
  for (final entry in entries) {
    final offset = out.length;
    final deflated = entry.body != null || entry.deflate;
    final body =
        entry.body ??
        (entry.deflate
            ? Uint8List.fromList(ZLibCodec(raw: true).encode(entry.data))
            : Uint8List.fromList(entry.data));
    final size = entry.size ?? entry.data.length;
    final described = entry.descriptor != null;
    final flags = 0x800 | (described ? 0x08 : 0);
    final method = deflated ? 8 : 0;
    final headerSize = described
        ? 0
        : entry.zip64Size != null
        ? 0xFFFFFFFF
        : size;
    final localName = utf8.encode(entry.localName ?? entry.name);
    final localExtra = entry.wideDescriptor
        ? (_Bytes()
                ..u16(1)
                ..u16(16)
                ..u64(0)
                ..u64(0))
              .take()
        : Uint8List(0);
    out.add(
      (_Bytes()
            ..u32(entry.brokenLocal ? 0x04034b51 : 0x04034b50)
            ..u16(45)
            ..u16(flags)
            ..u16(method)
            ..u16(0)
            ..u16(0x21)
            ..u32(0)
            ..u32(described ? 0 : body.length)
            ..u32(headerSize)
            ..u16(localName.length)
            ..u16(localExtra.length))
          .take(),
    );
    out
      ..add(localName)
      ..add(localExtra)
      ..add(body);
    if (described) {
      final descriptor = _Bytes()
        ..u32(0x08074b50)
        ..u32(0);
      if (entry.wideDescriptor) {
        descriptor
          ..u64(body.length)
          ..u64(entry.descriptor!);
      } else {
        descriptor
          ..u32(body.length)
          ..u32(entry.descriptor!);
      }
      out.add(descriptor.take());
    }
    final name = utf8.encode(entry.name);
    final extra = entry.zip64Size != null
        ? (_Bytes()
                ..u16(1)
                ..u16(8)
                ..u64(entry.zip64Size!))
              .take()
        : Uint8List(0);
    central
      ..add(
        (_Bytes()
              ..u32(0x02014b50)
              ..u16(entry.madeBy)
              ..u16(45)
              ..u16(flags)
              ..u16(method)
              ..u16(0)
              ..u16(0x21)
              ..u32(0)
              ..u32(body.length)
              ..u32(headerSize)
              ..u16(name.length)
              ..u16(extra.length)
              ..u16(0)
              ..u16(0)
              ..u16(0)
              ..u32(entry.attributes)
              ..u32(offset))
            .take(),
      )
      ..add(name)
      ..add(extra);
  }
  final directory = central.takeBytes();
  final start = out.length;
  out
    ..add(directory)
    ..add(
      (_Bytes()
            ..u32(0x06054b50)
            ..u16(0)
            ..u16(0)
            ..u16(entries.length & 0xFFFF)
            ..u16(entries.length & 0xFFFF)
            ..u32(directory.length)
            ..u32(start)
            ..u16(0))
          .take(),
    );
  return out.takeBytes();
}

/// Little-endian fields, appended.
final class _Bytes {
  final _out = BytesBuilder(copy: false);

  void u16(int value) => _out.add(
    (ByteData(2)..setUint16(0, value, Endian.little)).buffer.asUint8List(),
  );

  void u32(int value) => _out.add(
    (ByteData(
      4,
    )..setUint32(0, value & 0xFFFFFFFF, Endian.little)).buffer.asUint8List(),
  );

  void u64(int value) => _out.add(
    (ByteData(8)..setUint64(0, value, Endian.little)).buffer.asUint8List(),
  );

  Uint8List take() => _out.takeBytes();
}
