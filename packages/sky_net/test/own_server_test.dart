import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart';

void main() {
  String? kept(String typed) => ServerAddress.of(typed)?.text;

  test('a build that names no server has none', () {
    expect(kSyncServer, isEmpty);
    expect(ServerAddress.of(kSyncServer), isNull);
  });

  test('a path lies on the server, for a question and for a socket', () {
    final far = ServerAddress.of('https://server.example/')!;
    expect('${far.at('/v1/a')}', 'https://server.example/v1/a');
    expect('${far.at('/v1/a', isSocket: true)}', 'wss://server.example/v1/a');
    final near = ServerAddress.of('http://10.0.2.2:8799')!;
    expect('${near.at('/v1/a')}', 'http://10.0.2.2:8799/v1/a');
    expect('${near.at('/v1/a', isSocket: true)}', 'ws://10.0.2.2:8799/v1/a');
  });

  test('it is kept as scheme, host and port', () {
    for (final (typed, text, name) in [
      ('https://server.example', 'https://server.example', 'server.example'),
      (' https://Server.Example/ ', 'https://server.example', 'server.example'),
      (
        'HTTPS://server.example:443',
        'https://server.example',
        'server.example',
      ),
      ('server.example', 'https://server.example', 'server.example'),
      (
        'a.b-c.example:8443',
        'https://a.b-c.example:8443',
        'a.b-c.example:8443',
      ),
      ('https://192.0.2.7', 'https://192.0.2.7', '192.0.2.7'),
      ('https://nas', 'https://nas', 'nas'),
      ('nas:8787', 'http://nas:8787', 'nas:8787'),
      ('http://nas.local', 'http://nas.local', 'nas.local'),
      ('[fd00::1]:8787', 'http://[fd00::1]:8787', '[fd00::1]:8787'),
    ]) {
      final address = ServerAddress.of(typed);
      expect(address?.text, text, reason: typed);
      expect(address?.name, name, reason: typed);
      expect(ServerAddress.of(text), address, reason: 'read again: $typed');
    }
  });

  test('without https it is one in the home network alone', () {
    for (final host in [
      'nas',
      'localhost',
      'my_box',
      'nas.local',
      'a.nas.local',
      '10.0.0.1',
      '172.16.0.1',
      '172.31.255.255',
      '192.168.1.20',
      '169.254.3.4',
      '127.0.0.1',
      '[::1]',
      '[fd12:3456::1]',
      '[fe80::1]',
    ]) {
      expect(kept('http://$host:8787'), 'http://$host:8787', reason: host);
    }
    for (final host in [
      'server.example',
      'nas.local.example',
      'local.example',
      '192.0.2.7',
      '172.15.0.1',
      '172.32.0.1',
      '192.169.0.1',
      '11.0.0.1',
      '100.64.0.1',
      '10.example',
      '[2001:db8::1]',
      '[::ffff:192.168.1.1]',
    ]) {
      final read = ServerAddress.read('http://$host');
      expect(read.address, isNull, reason: host);
      expect(read.wantsHttps, isTrue, reason: host);
    }
  });

  test('what is no address of a server is none', () {
    for (final typed in [
      '',
      ' ',
      '::',
      'https://',
      'ftp://server.example',
      'javascript://server.example',
      'two words',
      'https://server.example/path',
      'https://server.example?a=1',
      'https://server.example/#a',
      'https://name@server.example',
      'https://name:word@server.example',
      r'https://server.example\@other.example',
      'https://server..example',
      'https://server.example.',
      'https://-server.example',
      'https://server.example:0',
      'https://server.example:99999',
      // A letter that looks like another.
      'https://sеrver.example',
      'https://sërver.example',
      'https://%73erver.example',
      // Numbers that a system reads as addresses out in the world.
      'http://134744072',
      'http://0x08080808',
      'http://010.0.0.1',
      'http://10.1',
      'http://10.0.0.256',
      'http://nas.8',
      'http://[fe80::1%25en0]',
    ]) {
      final read = ServerAddress.read(typed);
      expect(read.address, isNull, reason: typed);
      expect(read.wantsHttps, isFalse, reason: typed);
    }
  });

  test('it tells nothing of itself where it is printed', () {
    expect('${ServerAddress.of('https://server.example')}', 'ServerAddress');
  });
}
