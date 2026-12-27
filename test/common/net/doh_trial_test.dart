/// An address for DNS over HTTPS that somebody types: what of it is the address,
/// and that it is tried once, with the reason when it doesn't work.
library;

import 'dart:async' show Completer;
import 'dart:io' show HttpOverrides, HttpStatus;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart' show DohFailureReason;
import 'package:sky_test/sky_test.dart' show DohForm, DohReply, TestDohServer;
import 'package:skystream/common/net/doh_trial.dart';

void main() {
  test('an address is https with a host, typed with it or without, and without '
      'the end of a template', () {
    for (final (typed, address) in [
      ('https://dns.example/q', 'https://dns.example/q'),
      ('  https://dns.example/q\n', 'https://dns.example/q'),
      ('dns.example/q', 'https://dns.example/q'),
      ('dns.example:8443', 'https://dns.example:8443'),
      ('192.168.1.2/dns-query', 'https://192.168.1.2/dns-query'),
      ('https://dns.example/q{?dns}', 'https://dns.example/q'),
      ('HTTPS://dns.example/q?a=1#top', 'https://dns.example/q?a=1'),
    ]) {
      expect('${dohAddressOf(typed)}', address, reason: typed);
    }
    for (final typed in [
      '',
      '  ',
      '{?dns}',
      'https://',
      'http://dns.example/q',
      'tls://dns.example',
      'dns example',
      'https://dns.example/a b',
      'https://[',
    ]) {
      expect(dohAddressOf(typed), isNull, reason: typed);
    }
  });

  group('trying it', () {
    late TestDohServer dns;

    setUp(() async {
      dns = await TestDohServer.start(zone: {'example.com': '127.0.0.1'});
      addTearDown(dns.close);
    });

    /// Tries the stand-in, straight and never through a proxy that this machine
    /// may have.
    Future<DohFailureReason?> tried({Future<void>? stopped}) =>
        HttpOverrides.runZoned(
          () => ProviderContainer.test().read(dohTrialProvider)(
            dns.endpoint,
            stopped: stopped ?? Completer<void>().future,
          ),
          findProxyFromEnvironment: (_, _) => 'DIRECT',
        );

    test('says nothing against a service that knows the name, in either form, '
        'and asks no more than it has to', () async {
      expect(await tried(), isNull);
      expect(dns.questions, hasLength(1));
      dns.speaks = {DohForm.json};
      expect(await tried(), isNull);
    });

    test('says why it is none', () async {
      for (final (reply, reason) in <(DohReply, DohFailureReason)>[
        // A service that doesn't know a name that exists for good.
        (const DohReply.dns(code: 3), DohFailureReason.notDns),
        (const DohReply.http(HttpStatus.ok), DohFailureReason.notDns),
        (const DohReply.http(HttpStatus.forbidden), DohFailureReason.refused),
        (const DohReply.hangUp(), DohFailureReason.noAnswer),
      ]) {
        dns.reply = (_) => reply;
        expect(await tried(), reason, reason: '$reason');
      }
      await dns.close();
      expect(await tried(), DohFailureReason.noAnswer);
    });

    test('ends as soon as nobody wants to know any more, and closes its '
        'connection', () async {
      final asked = Completer<void>();
      dns.reply = (_) {
        asked.complete();
        return DohReply.hold(Completer<DohReply>().future);
      };
      final stopped = Completer<void>();
      final answer = tried(stopped: stopped.future);
      await asked.future;
      stopped.complete();
      await answer.timeout(const Duration(seconds: 2));
      await dns.questions.single.dropped.timeout(const Duration(seconds: 2));
    });
  });
}
