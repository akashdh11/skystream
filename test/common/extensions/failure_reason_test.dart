// Phase 4 (4A-5): what kept one add-on or scraper from answering, typed with
// its site and its error number, for the screens that tell of each one.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/extensions/failure_reason.dart';

/// An add-on whose address holds a made-up key.
const _addon = ExtensionId(
  ExtensionSystem.stremio,
  'https://addon.invalid/made-up-key/manifest.json',
);

void main() {
  test("each failure's problem, with its site and its error number", () {
    final problems = <Object, ExtensionProblem>{
      const ExtensionTimedOut(_addon, Duration(seconds: 55)):
          ExtensionProblem.tooSlow,
      const ExtensionNetworkFailed(_addon, 'connection reset'):
          ExtensionProblem.noNetwork,
      const ExtensionBlocked(_addon, 'site.invalid'):
          const ExtensionProblem.blocked('site.invalid'),
      const ExtensionNeedsPerson(_addon, 'site.invalid'):
          const ExtensionProblem.siteCheck('site.invalid'),
      const ExtensionHttpFailed(_addon, 503, 'site.invalid'):
          const ExtensionProblem.siteError(503, 'site.invalid'),
      const ExtensionCancelled(_addon): ExtensionProblem.cutShort,
      const ExtensionPasswordUnread(_addon, missing: true):
          ExtensionProblem.passwordLost,
      const ExtensionPasswordUnread(_addon, missing: false):
          ExtensionProblem.passwordShut,
      const ExtensionFailed(_addon, 'boom'): ExtensionProblem.other,
      const ExtensionCrashed(_addon, 'its worker left'): ExtensionProblem.other,
      StateError('boom'): ExtensionProblem.other,
    };
    for (final MapEntry(key: error, value: problem) in problems.entries) {
      expect(extensionProblemOf(error), problem, reason: '$error');
    }
  });

  test('two problems are one when their kind, their site and their number '
      'are', () {
    ExtensionProblem error(int status, String host) =>
        ExtensionProblem.siteError(status, host);
    expect(error(503, 'a.invalid'), error(503, 'a.invalid'));
    expect(error(503, 'a.invalid').hashCode, error(503, 'a.invalid').hashCode);
    expect(error(503, 'a.invalid'), isNot(error(502, 'a.invalid')));
    expect(error(503, 'a.invalid'), isNot(error(503, 'b.invalid')));
    // One host, two kinds. Not const: the compiler makes equal ones one.
    final host = ['a', 'invalid'].join('.');
    expect(
      ExtensionProblem.blocked(host),
      isNot(ExtensionProblem.siteCheck(host)),
    );
  });

  test('no address is in a problem, even when a failure names one where its '
      'site should be', () {
    const address = 'https://user:made-up-pass@site.invalid/made-up-key/x';
    for (final failure in const [
      ExtensionBlocked(_addon, address),
      ExtensionNeedsPerson(_addon, address),
      ExtensionHttpFailed(_addon, 500, address),
      ExtensionNetworkFailed(_addon, address),
      ExtensionFailed(_addon, address),
    ]) {
      final problem = extensionProblemOf(failure);
      final said = '$problem ${problem.host}';
      expect(said, isNot(contains('made-up')), reason: failure.kind);
      expect(said, isNot(contains('addon.invalid')), reason: failure.kind);
    }
    expect(
      extensionProblemOf(const ExtensionBlocked(_addon, address)).host,
      'https://site.invalid/…',
    );
    // Nor what looks like a person's key in the site's own name.
    const host = 'a1s2d3f4g5h6j7k8.site.invalid';
    for (final failure in const [
      ExtensionBlocked(_addon, host),
      ExtensionNeedsPerson(_addon, host),
      ExtensionHttpFailed(_addon, 500, host),
      ExtensionBlocked(_addon, 'https://$host/x'),
    ]) {
      final problem = extensionProblemOf(failure);
      expect(problem.host!.contains('….site.invalid'), isTrue);
      expect('$problem'.contains('a1s2d3f4g5h6j7k8'), isFalse);
    }
    // Nor any of an address without a scheme.
    expect(
      extensionProblemOf(const ExtensionBlocked(_addon, '//made-up/x')).host,
      '…',
    );
  });
}
