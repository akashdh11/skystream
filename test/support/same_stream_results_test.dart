// Plan 2I (Task 2I-5's fix rounds; Rulings 2I-31 and 2I-32): the shared
// comparison of the player's results fails on a difference in any field it is
// to compare, each subtitle's url, label and lang among them.
//
// The fields are StreamResult's own, read from its source with the repo's
// parser, as the architecture tests read classes: a field the class gains
// fails here, whatever its toJson takes, until it has a difference below, and
// that difference fails until the comparison takes the field.
import 'package:analyzer/dart/ast/ast.dart'
    show ClassDeclaration, FieldDeclaration;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show DrmKind, ExtensionId, ExtensionSystem, StreamResult, SubtitleFile;

import '../architecture/support/dart_sources.dart' show loadSources;
import 'same_stream_results.dart';

/// Where [StreamResult] is declared.
const _streamResultSource =
    'packages/sky_core/lib/src/entity/multimedia_item.dart';

/// The instance fields [StreamResult] declares, read from its source.
Set<String> _declaredFields() {
  final unit = loadSources([_streamResultSource]).single.unit;
  final declaration = unit.declarations
      .whereType<ClassDeclaration>()
      .singleWhere((node) => node.namePart.typeName.lexeme == 'StreamResult');
  return {
    for (final member in declaration.body.members.whereType<FieldDeclaration>())
      if (!member.isStatic)
        for (final variable in member.fields.variables) variable.name.lexeme,
  };
}

/// A subtitle with each of its fields given.
SubtitleFile _subtitle({
  String url = 'https://subs.test/en.srt',
  String label = 'English',
  String? lang = 'eng',
}) => SubtitleFile(url: url, label: label, lang: lang);

/// A result with every field given.
StreamResult _full({List<SubtitleFile>? subtitles}) => StreamResult(
  url: 'https://cdn.test/film.m3u8',
  source: '1080p · HDR',
  fileName: 'film.1080p.mkv',
  providerName: 'Bridge',
  quality: 1080,
  headers: const {'Referer': 'https://bridge.test/'},
  subtitles: subtitles ?? [_subtitle()],
  drmKid: 'made-up-kid',
  drmKey: 'made-up-key',
  licenseUrl: 'https://license.test/',
  drmKind: DrmKind.clearKey,
  mediaType: 'hls',
  interceptorHandle: 'cs3:1',
  bingeGroup: 'bridge-1080p',
  finder: const ExtensionId(ExtensionSystem.nuvio, 'bridge'),
  madeFrom: (magnet: 'magnet:?xt=urn:btih:abc', filename: 'film.mkv'),
);

/// [full] with one of its fields changed, by the field's name: one for each
/// field [StreamResult] declares.
Map<String, StreamResult> _fieldChanged(StreamResult full) => {
  'url': full.copyWith(url: 'https://cdn.test/other.m3u8'),
  'source': full.copyWith(source: '720p'),
  'fileName': full.copyWith(fileName: 'film.720p.mkv'),
  'quality': full.copyWith(quality: 720),
  'providerName': full.copyWith(providerName: 'Other'),
  'headers': full.copyWith(headers: const {'Referer': 'https://o.test/'}),
  'subtitles': full.copyWith(subtitles: const []),
  'drmKid': full.copyWith(drmKid: 'another-kid'),
  'drmKey': full.copyWith(drmKey: 'another-key'),
  'licenseUrl': full.copyWith(licenseUrl: 'https://other.test/'),
  'drmKind': full.copyWith(drmKind: DrmKind.widevine),
  'mediaType': full.copyWith(mediaType: 'dash'),
  'interceptorHandle': full.copyWith(interceptorHandle: 'cs3:2'),
  'bingeGroup': full.copyWith(bingeGroup: 'other'),
  'finder': full.copyWith(
    finder: const ExtensionId(ExtensionSystem.nuvio, 'other'),
  ),
  'madeFrom': full.copyWith(
    madeFrom: (magnet: 'magnet:?xt=urn:btih:abc', filename: 'other.mkv'),
  ),
};

void main() {
  test('the same results pass, with every field given or with none', () {
    expectSameStreamResult(_full(), _full());
    const bare = StreamResult(url: 'https://cdn.test/a.mp4', source: 'Auto');
    expectSameStreamResult(bare, bare);
    expectSameStreamResults([_full(), bare], [_full(), bare]);
  });

  test('a difference in any one field fails, each subtitle field included', () {
    final full = _full();
    final changed = <String, StreamResult>{
      ..._fieldChanged(full),
      "a subtitle's url": _full(
        subtitles: [_subtitle(url: 'https://subs.test/other.srt')],
      ),
      "a subtitle's label": _full(subtitles: [_subtitle(label: 'Eng')]),
      "a subtitle's lang": _full(subtitles: [_subtitle(lang: 'en')]),
    };
    for (final MapEntry(key: field, value: result) in changed.entries) {
      expect(
        () => expectSameStreamResult(result, full),
        throwsA(isA<TestFailure>()),
        reason: field,
      );
    }
    // Subtitles left out are not an empty list of them.
    const leftOut = StreamResult(url: 'https://cdn.test/a.mp4', source: 'Auto');
    expect(
      () => expectSameStreamResult(
        leftOut,
        const StreamResult(
          url: 'https://cdn.test/a.mp4',
          source: 'Auto',
          subtitles: [],
        ),
      ),
      throwsA(isA<TestFailure>()),
      reason: 'subtitles left out',
    );
    expect(
      () => expectSameStreamResults([full], [full, full]),
      throwsA(isA<TestFailure>()),
      reason: 'how many results',
    );
  });

  test('each field StreamResult declares has a difference the comparison is '
      'shown to catch', () {
    // Read from the class's source, so a field it gains fails here even when
    // its toJson leaves the field out.
    expect(_declaredFields(), unorderedEquals(_fieldChanged(_full()).keys));
  });
}
