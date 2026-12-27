// The passwords among a SkyStream plugin's preferences, cut out of whatever the
// plugin says (plan 6D, Task 6D-2; 6D-R5).
//
// Every value is made up. A test that finds one where it mustn't be says where,
// never what: so no matcher here gets the text itself.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show kRedactedPlaceholder, redactAndCut;
import 'package:sky_extensions/src/skystream/skystream_secrets.dart';

const _pass = r'Zq7"w\p &x/9';
const _masked = (masked: {'p1'}, plain: {'quality', 'site'});

/// Fails, saying [where], when [text] still holds [secret].
void _expectGone(String text, String secret, String where) =>
    expect(text.contains(secret), isFalse, reason: 'a value is left $where');

/// Checks that [told] is [expected], by yes or no: a failure would print what
/// is left of a password.
void _expectTold(String told, String expected, String where) =>
    expect(told == expected, isTrue, reason: 'the text is another one $where');

void main() {
  SkyStreamSecrets holding(Map<String, String> preferences) =>
      SkyStreamSecrets(_masked)..noteAll(preferences);

  final forms = <String, String>{
    'as it is': _pass,
    'as JSON writes it': jsonEncode(_pass),
    'as a component of an address': Uri.encodeComponent(_pass),
    'in small hex digits': Uri.encodeComponent(_pass)
        .replaceAllMapped(RegExp('%..'), (match) => match[0]!.toLowerCase()),
    'as a form writes it': Uri.encodeQueryComponent(_pass),
    'as a whole address writes it': Uri.encodeFull(_pass),
    'as HTML writes it': const HtmlEscape().convert(_pass),
    'as Base64': base64.encode(utf8.encode(_pass)),
    for (final user in ['', 'a', 'ab', 'abc'])
      'in the Base64 of a sign-in, after ${user.length + 1} characters': base64
          .encode(utf8.encode('$user:$_pass')),
    'in the Base64 an address takes': base64Url.encode(
      utf8.encode('u:$_pass~'),
    ),
  };
  for (final MapEntry(key: how, value: written) in forms.entries) {
    test('a password is found $how', () {
      final told = holding({'p1': _pass}).scrub('it said ($written) no');
      _expectGone(told, _pass, how);
      // What Base64 shares with its neighbours may stay: a few characters.
      _expectGone(
        told,
        written.length > 12
            ? written.substring(4, written.length - 4)
            : written,
        how,
      );
      expect(told.startsWith('it said ('), isTrue);
      expect(told.endsWith(' no'), isTrue);
    });
  }

  test('a password that holds another, and one that stands in a longer word, '
      'go whole', () {
    final secrets = SkyStreamSecrets((masked: {'a', 'b'}, plain: {}))
      ..noteAll({'a': 'gorse', 'b': 'gorsebush'});
    _expectTold(
      secrets.scrub('x gorsebush y'),
      'x $kRedactedPlaceholder y',
      'for the longer one',
    );
    _expectTold(
      secrets.scrub('x gorse y'),
      'x $kRedactedPlaceholder y',
      'for the one within it',
    );
    _expectGone(secrets.scrub('mygorsebushes'), 'gorse', 'in a longer word');
  });

  test(
    'a short one takes the word it stands in, so its place tells nothing',
    () {
      final secrets = holding({'p1': '42'});
      _expectTold(
        secrets.scrub('pin=42, pin42 and 1429, not 24'),
        'pin=$kRedactedPlaceholder, $kRedactedPlaceholder and '
            '$kRedactedPlaceholder, not 24',
        'for a short one',
      );
      // One that stands in the placeholder's own word leaves that alone.
      final both = SkyStreamSecrets((masked: {'a', 'b'}, plain: {}))
        ..noteAll({'a': 'red', 'b': 'heather'});
      _expectTold(
        both.scrub('heather'),
        kRedactedPlaceholder,
        'for one in the placeholder',
      );
    },
  );

  test('the start of one goes where the text was cut in it', () {
    final told = holding({'p1': 'heathergorse'}).scrub('it said heatherg');
    _expectGone(told, 'heath', 'at the end of a cut text');
  });

  test('white space around one is no part of it', () {
    _expectGone(holding({'p1': ' gorse '}).scrub('(gorse)'), 'gorse', 'bare');
  });

  test('a known setting that is no password stays in the text', () {
    expect(
      holding({'quality': '1080p', 'site': 'https://site.test/x'})
          .scrub('no 1080p at https://site.test/x'),
      'no 1080p at https://site.test/x',
    );
  });

  test('a key called like a password counts though no form names it', () {
    final secrets = SkyStreamSecrets()..note('api_key', 'q7');
    _expectTold(
      secrets.scrub('q7!'),
      '$kRedactedPlaceholder!',
      'for a key called like one',
    );
  });

  test('a value nobody knows counts, unless it can\'t be a password', () {
    final secrets = SkyStreamSecrets()
      ..noteAll({
        'p1': 'gorsebush',
        'on': 'true',
        'n': '3',
        'site': 'https://site.test',
        'scheme': 'https',
        '_provider_enabled_x': 'false',
        'page': 'p' * 600,
      });
    _expectTold(
      secrets.scrub('gorsebush true false 3 https://site.test ${'p' * 600}'),
      '$kRedactedPlaceholder true false 3 https://site.test ${'p' * 600}',
      'for a value nobody knows',
    );
    // Known now, and none.
    secrets.learn((masked: {}, plain: {'p1'}));
    expect(secrets.scrub('gorsebush'), 'gorsebush');
  });

  test('of an address nobody knows, what follows its host goes and the host '
      'stays, whatever else a script keeps with it', () {
    final secrets = SkyStreamSecrets()
      ..noteAll({
        'last': 'https://site.test/list/abcd?x=gorsebush',
        'port': 'http://other.test:8080/feed/gorse-9',
        'cache': '{"site":"https://third.test","seen":12}',
      });
    _expectTold(
      secrets.scrub('no answer from https://site.test/list/abcd?x=gorsebush'),
      'no answer from https://site.test$kRedactedPlaceholder',
      'for a whole address',
    );
    _expectTold(
      secrets.scrub('site.test, other.test:8080 and third.test are down'),
      'site.test, other.test:8080 and third.test are down',
      'for the hosts alone',
    );
    _expectGone(
      secrets.scrub('GET /list/abcd?x=gorsebush: 403'),
      'gorse',
      'in a path alone',
    );
    _expectGone(
      secrets.scrub('kept {"site":"https://third.test","seen":12}'),
      '"seen"',
      'for a text with an address in it',
    );
  });

  test('the sign-in in a long text a script keeps goes, and the text itself '
      'stays', () {
    final page =
        '{"proxy":"http://me:heather@site.test","page":"${'p' * 600}"}';
    final secrets = SkyStreamSecrets()..note('cache', page);
    _expectGone(secrets.scrub('it read $page'), 'heather', 'in the long text');
    expect(secrets.scrub('p' * 600), 'p' * 600);
  });

  test('the sign-ins in a page take no room from an ordinary value', () {
    final page = [
      for (var i = 0; i < 2000; i++) 'https://u$i:pw$i@site.test/$i',
    ].join(' ');
    final secrets = SkyStreamSecrets()
      ..note('cache', page)
      ..note('p1', 'a code of forty characters, of no known kind');
    _expectGone(
      secrets.scrub('it said: a code of forty characters, of no known kind'),
      'forty characters',
      'beside the page',
    );
  });

  for (final (what, declared) in [('a value', false), ('a password', true)]) {
    test('of a percent-encoded sign-in in $what, what it means goes too', () {
      const value = 'https://m%C3%A9:hea%40ther%3A1@site.test/feed';
      final secrets = declared
          ? holding({'p1': value})
          : (SkyStreamSecrets()..note('feed', value));
      final header = base64.encode(utf8.encode('mé:hea@ther:1'));
      for (final (where, text, gone) in [
        ('as it is written', 'hea%40ther%3A1 was refused', 'hea%40ther'),
        ('as it is meant', 'hea@ther:1 was refused', 'hea@ther'),
        ('with the name', 'signed in as mé:hea@ther:1', 'hea@ther'),
        ('in a header', 'Authorization: Basic $header', header),
      ]) {
        _expectGone(secrets.scrub(text), gone, where);
      }
    });
  }

  test('a sign-in with a quote, a space or an @ in it goes, in an address by '
      'itself and inside JSON', () {
    for (final password in [
      "o'neil-heath", 'o"neil-heath', 'o neil-heath', 'o<neil>heath', //
      'hea@ther', "'heather'",
    ]) {
      final address = 'https://me:$password@site.test/feed';
      for (final (where, value) in [
        ('by itself', address),
        ('without a path', 'https://me:$password@site.test'),
        // JSON puts a backslash before a quote, which ends an address: there
        // such a password goes only with the whole value.
        if (!password.contains('"'))
          (
            'inside JSON',
            jsonEncode({'proxy': address, 'mail': 'someone@site.test'}),
          ),
      ]) {
        final secrets = SkyStreamSecrets()..note('feed', value);
        _expectGone(secrets.scrub('refused: $password.'), password, where);
        _expectGone(secrets.scrub('refused: $address.'), password, where);
      }
    }
  });

  test('the sign-ins in a page under a name like a password\'s have a limit: '
      'past what a search holds, no text would tell anything', () {
    final page = [
      for (var i = 0; i < 4000; i++)
        'https://user$i:p%C3%A4ss%26w%C3%B6rd$i@site.test/$i',
    ].join(' ');
    final secrets = holding({
      'token': page,
      'p1': 'https://me:heather%20and%20gorse@site.test',
    });
    expect(secrets.scrub('the script failed'), 'the script failed');
    // A password of an ordinary length is under no limit.
    _expectGone(
      secrets.scrub('heather and gorse was refused'),
      'heather',
      'beside the page',
    );
  });

  test('a text with an email address in it is no sign-in', () {
    final secrets = SkyStreamSecrets()..note('about', 'Contact: me@site.test');
    expect(secrets.scrub('Contact its owner'), 'Contact its owner');
  });

  test('a key that an address holds as the name goes', () {
    for (final address in [
      'https://heathergorse@site.test/feed',
      'https://heathergorse:@site.test/feed',
      'https://heathergorse:x@site.test/feed',
      'heathergorse:@site.test:8080',
      'heathergorse:x@site.test:8080',
    ]) {
      final secrets = SkyStreamSecrets()..note('feed', address);
      _expectGone(
        secrets.scrub('heathergorse was refused'),
        'heathergorse',
        'by itself',
      );
    }
  });

  test('a sign-in that a script wrote without having one takes no word', () {
    final secrets = SkyStreamSecrets()
      ..note('proxy', 'http://undefined:undefined@site.test')
      ..note('mirror', 'http://null:@site.test');
    for (final said in ['undefined is not a function', 'it is null there']) {
      expect(secrets.scrub(said), said);
    }
  });

  test('a sign-in whose percent signs encode nothing goes as it is', () {
    for (final password in ['100%heather', 'heather%', 'heather%ff']) {
      final secrets = SkyStreamSecrets()
        ..note('feed', 'https://me:$password@site.test/feed');
      _expectGone(secrets.scrub('$password was refused'), 'heather', password);
    }
  });

  test('a declared password that is an address with a sign-in goes in its '
      'parts too', () {
    final secrets = holding({'p1': 'https://me:heather@site.test/feed'});
    _expectGone(secrets.scrub('heather was refused'), 'heather', 'by itself');
  });

  for (final (what, value) in [
    ('of an address', 'https://me:heather@site.test/feed'),
    ('of an address with no path', 'https://me:heather@site.test'),
    ('of a proxy', 'socks5://me:heather@site.test:1080'),
    ('of an address of any scheme', 'ftp://me:heather@site.test/feed'),
    (
      'of an address inside JSON',
      '{"proxy":"http://me:heather@site.test:80","on":true}',
    ),
    (
      'of an address that JSON writes with its slashes escaped',
      r'{"proxy":"http:\/\/me:heather@site.test:80\/"}',
    ),
    ('of a proxy without its scheme', 'me:heather@site.test:1080'),
    (
      'of the second address of a list',
      'https://a.test/x, https://me:heather@site.test/y',
    ),
  ]) {
    test('the sign-in $what goes wherever it stands, and a text about the host '
        'keeps that', () {
      final secrets = SkyStreamSecrets()..note('feed', value);
      for (final (where, text) in [
        ('in the value itself', 'got $value from the store'),
        ('by itself', 'signed in as me:heather'),
        ('as the password alone', 'the password heather was refused'),
        ('in another address', 'GET https://me:heather@site.test/other: 403'),
        (
          'as a header writes it',
          'Basic ${base64.encode(utf8.encode('me:heather'))}',
        ),
      ]) {
        final told = secrets.scrub(text);
        _expectGone(told, 'heather', where);
        _expectGone(told, base64.encode(utf8.encode('me:heather')), where);
      }
      expect(secrets.scrub('site.test is down'), 'site.test is down');
    });
  }

  test('what says nothing is none, also under a key called like a password, '
      'and is one where the plugin declares it', () {
    const nothing = [
      'null', 'undefined', 'true', 'false', '0', '1', 'yes', 'no', 'on', 'off',
      'True', ' null ', //
    ];
    for (final value in nothing) {
      final said = 'it said ${value.trim()} there';
      for (final key in ['session', 'token']) {
        expect(
          (SkyStreamSecrets()..note(key, value)).scrub(said),
          said,
          reason: key,
        );
      }
      _expectTold(
        holding({'p1': value.trim()}).scrub(said),
        'it said $kRedactedPlaceholder there',
        'for a declared password',
      );
    }
    // One that says nothing leaves the ones beside it what they are.
    final secrets = SkyStreamSecrets()
      ..note('token', 'null')
      ..note('token', 'gorsebush');
    _expectTold(
      secrets.scrub('null gorsebush'),
      'null $kRedactedPlaceholder',
      'for the one after it',
    );
  });

  test('of long passwords the newest always counts, and older ones while '
      'there is room', () {
    String long(String name) => ('-$name' * 4096).substring(0, 12 * 1024);
    final secrets = SkyStreamSecrets((masked: {'a', 'b'}, plain: {}))
      ..note('a', long('first'))
      ..note('a', 'gorsebush')
      ..note('a', long('second'))
      ..note('a', long('third'))
      ..note('b', long('other'));
    _expectTold(secrets.scrub(long('third')), kRedactedPlaceholder, 'new');
    _expectTold(secrets.scrub(long('other')), kRedactedPlaceholder, 'new too');
    _expectTold(secrets.scrub('gorsebush'), kRedactedPlaceholder, 'old, short');
    expect(
      [
        long('first'),
        long('second'),
      ].where((old) => secrets.scrub('x $old') == 'x $old').length,
      1,
      reason: 'there is room for one of the two',
    );
  });

  test('of two readings of one key, the careful one holds', () {
    final secrets = SkyStreamSecrets((masked: {}, plain: {'p1'}))
      ..note('p1', 'gorsebush')
      ..learn((masked: {'p1'}, plain: {}))
      ..learn((masked: {}, plain: {'p1'}));
    _expectGone(secrets.scrub('gorsebush'), 'gorse', 'after a second reading');
  });

  test('the value from before a change still counts, and what a script writes '
      'over and over stays small', () {
    final secrets = holding({'p1': 'gorsebush'})..note('p1', 'heather');
    _expectGone(secrets.scrub('gorsebush'), 'gorse', 'after a change');
    _expectGone(secrets.scrub('heather'), 'heather', 'new');
    for (var i = 0; i < 1000; i++) {
      secrets.note('p1', 'value-$i-of-it');
    }
    _expectGone(secrets.scrub('value-999-of-it'), '999', 'as the last');
    expect(secrets.scrub('value-1-of-it'), 'value-1-of-it');
  });

  test('the redaction after it reads all that was there: a password with a '
      'quote in it leaves no rest', () {
    final told = redactAndCut(
      'password=$_pass and more',
      scrub: holding({'p1': _pass}).scrub,
    );
    _expectGone(told, r'w\p', 'after the redaction');
  });

  test('nothing stored, nothing changed; and its toString tells nothing', () {
    expect(SkyStreamSecrets().scrub('all of it'), 'all of it');
    _expectGone('${holding({'p1': _pass})}', _pass, 'in the toString');
  });
}
