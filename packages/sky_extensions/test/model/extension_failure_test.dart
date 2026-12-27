import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart';

const ext = ExtensionId(ExtensionSystem.skystream, 'com.example.p');

void main() {
  test('each failure names its kind as drift stores it', () {
    final kinds = <ExtensionFailure, String>{
      const ExtensionTimedOut(ext, Duration(seconds: 90)): 'timeout',
      const ExtensionCancelled(ext): 'cancelled',
      const ExtensionOutOfMemory(ext, 64): 'outOfMemory',
      const ExtensionTooLarge(ext, 512, 256): 'tooLarge',
      const ExtensionCrashed(ext, 'worker exited'): 'crashed',
      const ExtensionNetworkFailed(ext, 'connection reset'): 'network',
      const ExtensionBlocked(ext, 'site.invalid'): 'network',
      const ExtensionNeedsPerson(ext, 'site.invalid'): 'needsPerson',
      const ExtensionFailed(ext, 'boom'): 'error',
      const ExtensionHttpFailed(ext, 503, 'site.invalid'): 'error',
    };
    kinds.forEach((failure, kind) {
      expect(failure.kind, kind);
      expect(failure.extension, ext);
      expect(failure.keep, kind != 'cancelled');
      expect(failure.message, isNotEmpty);
    });
  });

  test('a block and an error number keep their host and number, and read as '
      'the failures they are kinds of', () {
    const blocked = ExtensionBlocked(ext, 'site.invalid');
    expect(blocked, isA<ExtensionNetworkFailed>());
    expect(blocked.host, 'site.invalid');
    expect(
      blocked.message,
      'The network failed: site.invalid blocked this connection',
    );
    const refused = ExtensionHttpFailed(ext, 503, 'site.invalid');
    expect(refused, isA<ExtensionFailed>());
    expect((refused.status, refused.host), (503, 'site.invalid'));
    expect(refused.message, 'HTTP 503 from site.invalid');
  });

  test('a message is redacted and cut to 500 characters', () {
    final failure = ExtensionFailed(ext, 'token=abc123secret ${'x' * 900}');
    expect(failure.message, isNot(contains('abc123secret')));
    expect(failure.message.length, lessThanOrEqualTo(500));
  });

  test('the cut does not split a surrogate pair', () {
    final failure = ExtensionFailed(ext, '${'a' * 499}\u{1F600}');
    expect(failure.message, 'a' * 499);
  });

  const stremio = ExtensionId(
    ExtensionSystem.stremio,
    'https://addon.invalid/realdebrid=KEY123/manifest.json',
  );

  test('a message holds the host of an address, not its path', () {
    const failure = ExtensionNetworkFailed(
      stremio,
      'GET https://addon.invalid/realdebrid=KEY123/stream/movie/1.json failed',
    );
    expect(failure.message, contains('https://addon.invalid/…'));
    expect(failure.message, isNot(contains('KEY123')));
  });

  test('toString holds no secret and no address path', () {
    const failure = ExtensionFailed(
      stremio,
      'token=abc123secret at https://addon.invalid/realdebrid=KEY123/x',
    );
    final text = '$failure';
    expect(text, isNot(contains('abc123secret')));
    expect(text, isNot(contains('KEY123')));
    expect(text, contains('addon.invalid'));
  });

  test('a timeout names a sub-second wait in milliseconds', () {
    expect(
      const ExtensionTimedOut(ext, Duration(milliseconds: 800)).message,
      contains('800 ms'),
    );
    expect(
      const ExtensionTimedOut(ext, Duration(seconds: 30)).message,
      contains('30 seconds'),
    );
  });

  test("a site's name in a message leaves out a key it holds, and the host "
      'itself stays for whoever opens it', () {
    const host = 'a1s2d3f4g5h6j7k8.addon.test';
    const id = ExtensionId(ExtensionSystem.stremio, 'https://$host/m.json');
    for (final (failure, message, at) in const [
      (
        ExtensionBlocked(id, host),
        'The network failed: ….addon.test blocked this connection',
        host,
      ),
      (
        ExtensionNeedsPerson(id, host),
        '….addon.test needs you to open it and pass its check.',
        host,
      ),
      (ExtensionHttpFailed(id, 503, host), 'HTTP 503 from ….addon.test', host),
    ]) {
      // Yes or no: a failing test prints no key.
      expect(failure.message == message, isTrue, reason: failure.kind);
      expect('$failure'.contains('a1s2'), isFalse, reason: failure.kind);
      final kept = switch (failure) {
        ExtensionBlocked(:final host) => host,
        ExtensionNeedsPerson(:final host) => host,
        ExtensionHttpFailed(:final host) => host,
        _ => '',
      };
      expect(kept == at, isTrue, reason: failure.kind);
    }
  });

  test('a scrubbed error keeps the number its site answered with', () {
    const failure = ExtensionFailed(
      ExtensionId(ExtensionSystem.stremio, 'https://a.test/m.json'),
      'no manifest at x',
      status: 404,
      otherSystem: ExtensionSystem.nuvio,
    );
    expect(failure.scrubbed((text) => 'no manifest').status, 404);
    expect(
      failure.scrubbed((text) => 'no manifest').otherSystem,
      ExtensionSystem.nuvio,
    );
    expect(failure.scrubbed((text) => text), same(failure));
  });

  test("a sentence of the app's own is none of the extension's words, also "
      'after a scrub', () {
    const said = ExtensionFailed(ext, 'x is not defined');
    expect((said.isOurs, said.ownWords), (false, 'x is not defined'));
    const ours = ExtensionFailed(ext, 'the run failed at x', isOurs: true);
    expect((ours.message, ours.ownWords), ('the run failed at x', null));
    expect(ours.scrubbed((text) => 'the run failed').ownWords, isNull);
    expect(const ExtensionShowedNothing(ext).ownWords, isNull);
    expect(const ExtensionPasswordUnread(ext, missing: true).ownWords, isNull);
  });
}
