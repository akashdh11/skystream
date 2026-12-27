// Plan 5D (Task 5D-9): what the name of a release says of its languages. Every
// name is made up.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show StreamResult;
import 'package:skystream/common/downloads/download_link.dart' show LinkPattern;
import 'package:skystream/common/downloads/release_name.dart';

StreamResult _of(String name) => StreamResult(
  url: 'magnet:?xt=urn:btih:abc&dn=${Uri.encodeQueryComponent(name)}&tr=x',
  source: '1080p',
  providerName: 'Alpha',
);

void main() {
  test('the name in a magnet', () {
    expect(nameInMagnet(_of('A b+c.mkv').url), 'A b+c.mkv');
    expect(nameInMagnet('magnet:?xt=urn:btih:abc'), isNull);
    expect(nameInMagnet('magnet:?dn=%20'), isNull);
    for (final damaged in ['%E0%A4%A', '%zz', '%FFb', '%E0%A4']) {
      expect(nameInMagnet('magnet:?dn=$damaged'), isNull, reason: damaged);
    }
  });

  test('the languages, in one spelling, and never two letters', () {
    for (final (name, languages) in [
      ('Series.S01E02.1080p.HIN-ENG.mkv', {'hindi', 'english'}),
      ('Series S01E02 1080p DUAL Kannada', {'several', 'kannada'}),
      ('It Said Hi S01E02 1080p', <String>{}),
      ('Series.S01E02.TRUEFRENCH.1080p', {'french'}),
    ]) {
      expect(languagesOf(_of(name)), languages, reason: name);
    }
    // One that debrid has made is called as the file that it was made from.
    expect(
      languagesOf(
        const StreamResult(
          url: 'https://cdn.site.test/a',
          source: '1080p',
          madeFrom: (magnet: 'magnet:?dn=Hindi', filename: 'a.Tamil.mkv'),
        ),
      ),
      {'hindi', 'tamil'},
    );
  });

  test('one speaks as another when it names all of its languages, or '
      'several', () {
    bool alike(String name, String like) =>
        speaksAlike(_of(name), LinkPattern.of(_of(like)));
    expect(alike('A Hindi', 'B Hindi English'), isFalse);
    expect(alike('A English', 'B Dual Audio Hindi English'), isFalse);
    expect(alike('A Hindi English Tamil', 'B Hindi English'), isTrue);
    expect(alike('A Dual Audio', 'B Hindi English'), isTrue);
    expect(alike('A French', 'B Hindi'), isFalse);
    expect(alike('A', 'B Hindi'), isFalse);
    expect(alike('A MULTI', 'B Hindi'), isTrue);
    expect(alike('A French', 'B DUAL'), isFalse);
    expect(alike('A', 'B DUAL'), isFalse);
    expect(alike('A Hindi English', 'B DUAL'), isTrue);
    expect(alike('A French', 'B'), isTrue);
    expect(alike('A VOSTFR', 'B TRUEFRENCH'), isFalse);
    expect(alike('A VOSTFR', 'B VOSTFR'), isTrue);
  });

  test('a film keeps its language where the other names it, or names none', () {
    bool keeps(String name, String now) =>
        keepsLanguage(_of(name), now: _of(now));
    expect(keeps('A Hindi', 'B English'), isFalse);
    expect(keeps('A English', 'B English'), isTrue);
    expect(keeps('A Hindi English', 'B English'), isTrue);
    expect(keeps('A English', 'B Hindi English'), isFalse);
    expect(keeps('A', 'B English'), isTrue);
    expect(keeps('A MULTI', 'B English'), isTrue);
    expect(keeps('A Hindi', 'B'), isFalse, reason: 'nobody knows what plays');
    expect(keeps('A Hindi Tamil', 'B'), isFalse);
    expect(keeps('A Dual Audio Hindi', 'B'), isTrue);
    expect(keeps('A', 'B'), isTrue);
    expect(keeps('A Hindi', 'B DUAL'), isFalse);
    expect(keeps('A Hindi English', 'B DUAL'), isTrue);
  });
}
