// What an add-on wrote into the name of a link: its quality, its size and who
// shares it.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_test/sky_test.dart' show threadTime;
import 'package:skystream/features/player/domain/source_facts.dart';

void main() {
  const mega = 1024 * 1024;
  int gigas(double count) => (count * 1024 * mega).round();
  StreamResult source(String label) =>
      StreamResult(url: 'https://example.test/a', source: label);

  test('lifts quality, size and seeders out of a torrent label', () {
    final facts = sourceFactsOf(
      source('Lumentrio 1080p · The.Body.WEB-DL · 2.13 GB · 👤 45'),
    );

    expect(facts.quality, '1080p');
    expect(facts.bytes, gigas(2.13));
    expect(facts.seeders, 45);
  });

  test('does not print the size and seeders twice', () {
    final facts = sourceFactsOf(source('1080p | 2.13 GB | 45 seeders'));

    expect(facts.title, isNot(contains('GB')));
    expect(facts.title, isNot(contains('seeders')));
    expect(facts.title, '1080p');
  });

  test('reads the spelled-out and prefixed seeder forms', () {
    expect(sourceFactsOf(source('4K · Seeders: 7')).seeders, 7);
    expect(sourceFactsOf(source('720p S: 12')).seeders, 12);
  });

  test('does not mistake a season number for a seeder count', () {
    expect(sourceFactsOf(source('Show.S02E04.1080p.WEB')).seeders, isNull);
  });

  test('reads units and separators as they are written', () {
    expect(sourceFactsOf(source('700 mb')).bytes, 700 * mega);
    expect(sourceFactsOf(source('1,5GiB')).bytes, gigas(1.5));
    expect(sourceFactsOf(source('2.0 GB')).bytes, gigas(2));
  });

  test('has the rest of a label for a line that says the quality', () {
    for (final (label, beside) in [
      ('Orbit · 4K · HDR · 6.4 GB', 'Orbit · HDR'),
      ('Orbit 2160p HDR', 'Orbit HDR'),
      ('[1080P SDR WEB-DL – 10.1 GB]', '[SDR WEB-DL]'),
      ('1080p | 2.13 GB | 45 seeders', ''),
      // The name of a file is one word.
      ('Film.2160p.WEB', 'Film.2160p.WEB'),
      ('Server 2', 'Server 2'),
    ]) {
      expect(sourceFactsOf(source(label)).beside, beside, reason: label);
    }
  });

  test('leaves no empty brackets where a size or the seeders stood', () {
    for (final (label, title) in [
      ('Mirror [Fast] - 1080 [2.4 GB]', 'Mirror [Fast] - 1080'),
      ('[2160p SDR WEB-DL – 10.1 GB]', '[2160p SDR WEB-DL]'),
      ('Film [2.4 GB | 1080p] WEB', 'Film [1080p] WEB'),
      ('Film (👤 45) – (2.4 GB)', 'Film'),
      ('Film – 2.4 GB – WEB', 'Film · WEB'),
      ('Film {2.4 GB} 👤 45 [Dual-Audio]', 'Film [Dual-Audio]'),
      // Nothing was lifted out of these.
      ('Film — Part 2 [WEB-DL] (2024)', 'Film — Part 2 [WEB-DL] (2024)'),
      ('[2.4 GB]', '[2.4 GB]'),
      ('[ ]', '[ ]'),
    ]) {
      expect(sourceFactsOf(source(label)).title, title, reason: label);
    }
  });

  test('reads a label of any length in well under a second', () {
    for (final label in [
      '1' * 100000,
      '${'1' * 20000} GB',
      '${'1' * 20000} seeds',
      'seeds${' ' * 20000}',
      '- ' * 50000,
      '[' * 100000,
      '[${'–' * 100000}',
    ]) {
      final used = threadTime(() => sourceFactsOf(source(label)));
      expect(used.inMilliseconds, lessThan(1000));
    }
  });

  test('a bitrate is no size, and stays in the name', () {
    for (final name in [
      'Trailer_512kb (mp4)',
      'Film 8 Mb/s',
      'Film 8 MB / sec',
      'Film 900 KB',
    ]) {
      expect(sourceFactsOf(source(name)).bytes, isNull, reason: name);
      expect(sourceFactsOf(source(name)).title, name);
    }
    expect(
      sourceFactsOf(source('Trailer_512kb.mp4 · 12.3 MB')).bytes,
      (12.3 * mega).round(),
    );
    expect(sourceFactsOf(source('Film · 8 Mb/s · 2.1 GB')).bytes, gigas(2.1));
    for (final name in ['Film 1.4GB/S:12', 'Film 1.4 GB/Seeds 12']) {
      expect(sourceFactsOf(source(name)).bytes, gigas(1.4), reason: name);
    }
  });

  test('a size after a word for seeders is the size', () {
    for (final name in ['S: 12 GB', '👤 12 GB', 'Seeds 12 GB']) {
      final facts = sourceFactsOf(source('Film 720p $name'));
      expect(facts.bytes, gigas(12), reason: name);
      expect(facts.seeders, isNull, reason: name);
      expect(facts.title, startsWith('Film 720p'), reason: name);
    }
  });

  test('says nothing about quality it cannot see', () {
    expect(sourceFactsOf(source('Server 2')).quality, isNull);
    expect(sourceFactsOf(source('Server 2')).title, 'Server 2');
  });

  test('collapses a multi-line label into one readable line', () {
    final facts = sourceFactsOf(source('Lumentrio\n1080p\n\nWEB-DL'));

    expect(facts.title, 'Lumentrio 1080p WEB-DL');
  });

  test('never returns an empty title, whatever it removed', () {
    expect(sourceFactsOf(source('2.13 GB')).title, isNotEmpty);
  });
}
