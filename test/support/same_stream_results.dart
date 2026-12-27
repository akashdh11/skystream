// Plan 2I (Task 2I-5's fix round; Ruling 2I-31): how a test tells that two of
// the player's results are the same. Neither StreamResult nor SubtitleFile
// has an `==`, so they are compared field by field: every field of a result,
// and each subtitle's url, label and lang. The one mapping's tests and the
// registry's use it, so a result that gains a field the mapping sets is
// compared everywhere at once.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show StreamResult;

/// [actual] is [expected], field by field: all of [StreamResult]'s fields
/// (`url`, `source`, `fileName`, `quality`, `providerName`, `headers`, `drmKid`,
/// `drmKey`, `licenseUrl`, `drmKind`, `mediaType`, `interceptorHandle`,
/// `bingeGroup`, `finder`, `madeFrom` and `subtitles`), and each subtitle's
/// `url`, `label` and `lang`, in order. A failure names [reason] and the field.
void expectSameStreamResult(
  StreamResult actual,
  StreamResult expected, {
  String reason = 'the result',
}) {
  expect(actual.url, expected.url, reason: '$reason: url');
  expect(actual.source, expected.source, reason: '$reason: source');
  expect(actual.fileName, expected.fileName, reason: '$reason: fileName');
  expect(actual.quality, expected.quality, reason: '$reason: quality');
  expect(
    actual.providerName,
    expected.providerName,
    reason: '$reason: providerName',
  );
  expect(actual.headers, expected.headers, reason: '$reason: headers');
  expect(actual.drmKid, expected.drmKid, reason: '$reason: drmKid');
  expect(actual.drmKey, expected.drmKey, reason: '$reason: drmKey');
  expect(actual.licenseUrl, expected.licenseUrl, reason: '$reason: licenseUrl');
  expect(actual.drmKind, expected.drmKind, reason: '$reason: drmKind');
  expect(actual.mediaType, expected.mediaType, reason: '$reason: mediaType');
  expect(
    actual.interceptorHandle,
    expected.interceptorHandle,
    reason: '$reason: interceptorHandle',
  );
  expect(actual.bingeGroup, expected.bingeGroup, reason: '$reason: bingeGroup');
  expect(actual.finder, expected.finder, reason: '$reason: finder');
  expect(actual.madeFrom, expected.madeFrom, reason: '$reason: madeFrom');
  final got = actual.subtitles;
  final want = expected.subtitles;
  // Null and an empty list differ: the player reads null as none given.
  expect(got?.length, want?.length, reason: '$reason: how many subtitles');
  for (var i = 0; i < (want?.length ?? 0); i++) {
    expect(
      (got![i].url, got[i].label, got[i].lang),
      (want![i].url, want[i].label, want[i].lang),
      reason: '$reason: subtitle $i',
    );
  }
}

/// [actual] is [expected], as many results, each the same as the one at its
/// place ([expectSameStreamResult]).
void expectSameStreamResults(
  List<StreamResult> actual,
  List<StreamResult> expected,
) {
  expect(actual, hasLength(expected.length), reason: 'how many results');
  for (var i = 0; i < expected.length; i++) {
    expectSameStreamResult(actual[i], expected[i], reason: 'result $i');
  }
}
