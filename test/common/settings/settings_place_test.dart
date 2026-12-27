/// Where in Settings a page is, written as a part of an address. It comes from
/// outside (a link, a restored location), so most of this is about what is no
/// place.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/settings/settings_place.dart';

void main() {
  test('reads a section, a page and a page of that page', () {
    final section = SettingsPlace.tryParse('general')!;
    expect(section.section, 'general');
    expect(section.pages, isEmpty);

    final page = SettingsPlace.tryParse('app/developer')!;
    expect(page.section, 'app');
    expect(page.pages, ['developer']);

    // As deep as it goes, with the 16 hex digits that name a repository.
    final sub = SettingsPlace.tryParse('skystream/0123456789abcdef/x-1')!;
    expect(sub.section, 'skystream');
    expect(sub.pages, ['0123456789abcdef', 'x-1']);
  });

  test('reads back what it wrote', () {
    for (final path in ['general', 'app/developer', 'a/b-2/3']) {
      final place = SettingsPlace.tryParse(path)!;
      expect('$place', path);
      expect(SettingsPlace.tryParse('$place'), place);
    }
  });

  test('is equal to another of the same path only', () {
    final place = SettingsPlace.tryParse('app/developer');
    expect(place, SettingsPlace.tryParse('app/developer'));
    expect(place.hashCode, SettingsPlace.tryParse('app/developer').hashCode);
    expect(place, isNot(SettingsPlace.tryParse('app')));
    expect(place, isNot(SettingsPlace.tryParse('app/storage')));
  });

  test('has the place it was opened from, and a section has none', () {
    final sub = SettingsPlace.tryParse('app/developer/logs')!;
    expect(sub.parent, SettingsPlace.tryParse('app/developer'));
    expect(sub.parent!.parent, SettingsPlace.tryParse('app'));
    expect(sub.parent!.parent!.parent, isNull);
  });

  test('refuses anything that is no path of ids', () {
    for (final path in [
      '',
      '/',
      '/general',
      'general/',
      'app//developer',
      '..',
      'app/..',
      '../app',
      '.',
      'app%2Fdeveloper',
      'app%2fdeveloper',
      r'app\developer',
      'General',
      'app/Developer',
      'app developer',
      ' app',
      'app\n',
      'app?x=1',
      'app#x',
      'app_developer',
      'général',
      'ａpp', // a full-width letter
      'general.language',
    ]) {
      expect(SettingsPlace.tryParse(path), isNull, reason: '"$path"');
    }
  });

  test('is at most three deep', () {
    expect(SettingsPlace.tryParse('a/b/c'), isNotNull);
    expect(SettingsPlace.tryParse('a/b/c/d'), isNull);
  });

  test('refuses a very long text, whatever it holds', () {
    expect(SettingsPlace.tryParse('a' * 100), isNotNull);
    expect(SettingsPlace.tryParse('a' * 101), isNull);
    expect(SettingsPlace.tryParse('a' * 1000000), isNull);
    expect(SettingsPlace.tryParse('a/' * 500000), isNull);
  });
}
