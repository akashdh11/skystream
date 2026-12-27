import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart';

/// An address of a person's own, in its path and in its query.
final _own = Uri.parse('https://api.site.test/of-one-person/list?for=them#top');

Uri _addressOf(
  Uri url, {
  String method = 'GET',
  Map<String, String> headers = const {},
}) => checkAddressOf(url, method: method, header: (name) => headers[name]);

void main() {
  test('a page load is checked at its own address', () {
    for (final headers in const [
      <String, String>{},
      {'accept': '*/*'},
      {'accept': 'text/html,application/xhtml+xml,application/xml;q=0.9'},
    ]) {
      expect(_addressOf(_own, headers: headers), _own, reason: '$headers');
    }
    expect(_addressOf(_own, method: 'get'), _own);
  });

  test('what a browser would not navigate to is checked at the root of its '
      'host, with nothing of its path or its query', () {
    final root = Uri.parse('https://api.site.test/');
    for (final method in ['POST', 'PUT', 'HEAD']) {
      expect(_addressOf(_own, method: method), root, reason: method);
    }
    for (final headers in const [
      {'accept': 'application/json'},
      {'accept': 'application/json, text/plain, */*'},
      {'accept': 'Application/JSON'},
      {'x-requested-with': 'XMLHttpRequest'},
    ]) {
      expect(_addressOf(_own, headers: headers), root, reason: '$headers');
    }
  });

  test(
    'what is filed of an address has neither its query nor its fragment, and '
    'no user',
    () {
      for (final (url, filed) in [
        ('$_own', 'https://api.site.test/of-one-person/list'),
        (
          'http://someone@site.test:8080/a%20b/?b=c',
          'http://site.test:8080/a%20b/',
        ),
        ('https://site.test?b=c', 'https://site.test'),
        ('https://site.test/film/7', 'https://site.test/film/7'),
        ('https://[2001:db8::1]:8443/x?b=c', 'https://[2001:db8::1]:8443/x'),
      ]) {
        expect('${withoutQuery(Uri.parse(url))}', filed);
      }
    },
  );

  test('the root keeps the scheme and the port, and takes no user along', () {
    expect(
      '${_addressOf(Uri.parse('http://site.test:8080/a?b=c'), method: 'POST')}',
      'http://site.test:8080/',
    );
    expect(
      '${_addressOf(_own.replace(userInfo: 'someone'), method: 'POST')}',
      'https://api.site.test/',
    );
  });
}
