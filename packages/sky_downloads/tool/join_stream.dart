// Joins an HLS stream on the disk to one file, as the app does (plan 5D, 5D-3):
//
//   dart run tool/join_stream.dart LIST OUT [--kill]
//
// With --kill only what the joiner writes down is left after each part of the
// picture. The file must be the same.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:sky_downloads/src/hls/hls_list.dart';
import 'package:sky_downloads/src/hls/joiner.dart';
import 'package:sky_downloads/src/hls/language_code.dart';
import 'package:sky_downloads/src/hls/mp4_joiner.dart';
import 'package:sky_downloads/src/hls/ts_joiner.dart';
import 'package:sky_downloads/src/hls/ts_packets.dart';

void main(List<String> arguments) {
  final [list, out, ...rest] = arguments;
  final isKilled = rest.contains('--kill');
  final folder = p.dirname(list);
  String path(Uri address) => p.join(folder, address.path.substring(1));
  HlsList read(String file) => readHls(
    File(p.join(folder, file)).readAsStringSync(),
    Uri.parse('http://disk/'),
  );

  final (picture, sounds, languages) = switch (read(p.basename(list))) {
    final HlsMedia media => (media, <HlsMedia>[], <String?>[]),
    HlsMaster(:final pictures, :final tracks) => (
      read(pictures.first.address.path.substring(1)) as HlsMedia,
      [
        for (final track in tracks)
          read(track.address!.path.substring(1)) as HlsMedia,
      ],
      [for (final track in tracks) languageOfTrack(track.language, track.name)],
    ),
  };

  final stretches = [
    stretchesOf(picture),
    for (final sound in sounds) stretchesOf(sound, picture: picture),
  ];
  final starts = [
    startsOf(picture),
    for (final sound in sounds) startsOf(sound),
  ];
  StreamPart load(int list, int index) {
    final part = (list == 0 ? picture : sounds[list - 1]).parts[index];
    return StreamPart(
      _read(path(part.address), part.range),
      stretch: stretches[list][index],
      at: starts[list][index],
      gap: part.gap,
      head: switch (part.head?.address) {
        null => null,
        final head => _read(path(head), part.head!.range),
      },
    );
  }

  final head = load(0, 0).head;
  final isMp4 = head != null && !isTsHead(head);
  var joiner = isMp4
      ? Mp4Joiner(
          head: head,
          soundHeads: [
            for (var k = 1; k <= sounds.length; k++) load(k, 0).head!,
          ],
          languages: languages,
          parts: picture.parts.length,
        ) as Joiner
      : TsJoiner(languages: languages, length: picture.reach);

  final file = File(out).openSync(mode: FileMode.write)
    ..writeFromSync(joiner.begin());
  final watch = Stopwatch()..start();
  final places = <JoinedPlace>[];
  var most = 0;
  var from = 0;
  while (true) {
    final isLast = !isKilled || from == picture.parts.length;
    final steps = joinOrder(
      picture,
      sounds,
      from: from,
      soundsFrom: [for (var k = 0; k < sounds.length; k++) joiner.soundFrom(k)],
    );
    for (final (:sound, :part) in steps) {
      if (sound != null) {
        joiner.addSound(sound, part, load(sound + 1, part));
        continue;
      }
      final (:bytes, :place) = joiner.addPicture(load(0, part));
      file.writeFromSync(bytes);
      places.add(place);
      from = part + 1;
      if (isKilled) break;
    }
    if (isLast) break;
    final plain = jsonEncode(joiner.toPlain());
    if (plain.length > most) most = plain.length;
    joiner = isMp4
        ? Mp4Joiner.fromPlain(jsonDecode(plain))
        : TsJoiner.fromPlain(
            jsonDecode(plain),
            languages: languages,
            length: picture.reach,
          );
  }
  final (:tail, :fill) = joiner.finish(places);
  file.writeFromSync(tail);
  for (final (:at, :bytes) in fill) {
    file
      ..setPositionSync(at)
      ..writeFromSync(bytes);
  }
  file.closeSync();
  stdout.writeln(
    '${p.basename(out)}: ${File(out).lengthSync()} bytes in '
    '${watch.elapsedMilliseconds} ms${isKilled ? ', state $most' : ''}',
  );
}

Uint8List _read(String path, HlsRange? range) {
  final all = File(path).readAsBytesSync();
  if (range == null) return all;
  return Uint8List.sublistView(all, range.from, range.from + range.length);
}
