// Where an address in Settings leads, and how it is spelled where there is one
// pane and where there are two (plan 6A, R1 and R2), with nothing but the address
// and a tree of places. What the router makes of it is settings_routes_test.dart's
// and settings_spelling_test.dart's.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show AppDestination;
import 'package:skystream/app/router/settings_location.dart';
import 'package:skystream/app/settings/app_settings.dart' show appSettings;
import 'package:skystream/common/settings/settings.dart' show SettingsPlace;

/// The places there are in these tests.
const _places = {'general', 'app', 'app/developer', 'app/developer/logs'};

/// The nearest of [_places] that [place] is, or is under.
SettingsPlace? _nearest(SettingsPlace place) {
  for (SettingsPlace? at = place; at != null; at = at.parent) {
    if (_places.contains(at.toString())) return at;
  }
  return null;
}

String? _from(String address, {bool twoPanes = false}) =>
    settingsLocation(Uri.parse(address), twoPanes: twoPanes, nearest: _nearest);

/// What the router makes of [address] when it must not ask the tree.
String? _withoutTree(String address, {required bool twoPanes}) =>
    settingsLocation(
      Uri.parse(address),
      twoPanes: twoPanes,
      nearest: (place) => fail('$address asked for $place'),
    );

void main() {
  test('a page is at its place under the tab, or in the query of the tab', () {
    expect(kSettingsPath, AppDestination.settings.path);
    final place = SettingsPlace.tryParse('app/developer');
    expect(settingsLocationOf(null), '/settings');
    expect(settingsLocationOf(null, twoPanes: true), '/settings');
    expect(settingsLocationOf(place), '/settings/app/developer');
    expect(
      settingsLocationOf(place, twoPanes: true),
      '/settings?at=app/developer',
    );

    SettingsPlace? at(String address) => settingsPlaceIn(Uri.parse(address));
    for (final named in [
      '/settings/app/developer',
      '/settings?at=app/developer',
      '/settings?at=app%2Fdeveloper',
      'skystreamapp://open/settings?at=app/developer',
    ]) {
      expect(at(named), place, reason: named);
    }
    for (final none in [
      '/settings',
      '/settings?at',
      '/settings?at=',
      '/settings?at=A',
      '/settings?at=%FF',
      '/settings?to=app',
      '/settings/A',
      '/home/grid',
      '/home?at=app',
      '/title',
    ]) {
      expect(at(none), isNull, reason: none);
    }
  });

  // What an address becomes with one pane, and with two; null where it stays.
  const spelled = <String, (String? onePane, String? twoPanes)>{
    // The list has one spelling.
    '/settings': (null, null),
    '/settings?from=somewhere': (null, null),
    '/settings?at=': (null, null),
    '/settings?at': (null, null),
    // A page has two.
    '/settings/general': (null, '/settings?at=general'),
    '/settings?at=general': ('/settings/general', null),
    '/settings/app/developer/logs': (null, '/settings?at=app/developer/logs'),
    '/settings?at=app/developer/logs': ('/settings/app/developer/logs', null),
    // However the query is written, and whatever else is in it.
    '/settings?at=app%2Fdeveloper': ('/settings/app/developer', null),
    '/settings?at=%61pp': ('/settings/app', null),
    '/settings?from=somewhere&at=app': ('/settings/app', null),
    '/settings?at=general&at=app': ('/settings/app', null),
    '/settings/general?from=somewhere': (null, '/settings?at=general'),
    // The path counts where both name a page.
    '/settings/app?at=general': (null, '/settings?at=app'),
    // Nothing is there: the nearest above it, or the list.
    '/settings/nothing': ('/settings', '/settings'),
    '/settings?at=nothing': ('/settings', '/settings'),
    '/settings/app/nothing': ('/settings/app', '/settings?at=app'),
    '/settings?at=app/nothing': ('/settings/app', '/settings?at=app'),
    '/settings?at=app/Nothing': ('/settings/app', '/settings?at=app'),
    '/settings?at=app/': ('/settings/app', '/settings?at=app'),
    '/settings?at=app/developer/logs/more': (
      '/settings/app/developer/logs',
      '/settings?at=app/developer/logs',
    ),
    '/settings/': ('/settings', '/settings'),
    // A query that names no place, or can't be read, names none.
    '/settings?at=General': (null, null),
    '/settings?at=/app': (null, null),
    '/settings?at=%FF': (null, null),
    '/settings?at=app&from=%FF': (null, null),
    // An old address.
    '/settings/dev-play': (
      '/settings/app/developer',
      '/settings?at=app/developer',
    ),
    // Settings is not there.
    '/home': (null, null),
    '/home?at=app': (null, null),
    '/title?at=app': (null, null),
  };

  test(
    'a page over a title has its place in the query, and its address is none '
    "of the tab's",
    () {
      final place = SettingsPlace.tryParse('app/developer');
      expect(settingsOverTitleLocationOf(null), '/title-settings');
      expect(
        settingsOverTitleLocationOf(place),
        '/title-settings?at=app/developer',
      );
      SettingsPlace? at(String address) =>
          settingsPlaceOverTitle(Uri.parse(address));
      for (final named in [
        '/title-settings?at=app/developer',
        '/title-settings?at=app%2Fdeveloper',
        'skystreamapp://open/title-settings?at=app/developer',
      ]) {
        expect(at(named), place, reason: named);
      }
      for (final none in [
        '/title-settings',
        '/title-settings?at',
        '/title-settings?at=',
        '/title-settings?at=A',
        '/title-settings?at=%FF',
        '/title-settings?to=app',
      ]) {
        expect(at(none), isNull, reason: none);
      }
      // Neither spelling's rules are for it.
      for (final twoPanes in [false, true]) {
        const over = '/title-settings?at=app/nothing';
        expect(_withoutTree(over, twoPanes: twoPanes), isNull);
        expect(settingsPlaceIn(Uri.parse(over)), isNull);
      }
    },
  );

  test('an address gets the spelling of the layout there is', () {
    spelled.forEach((address, to) {
      final (onePane, twoPanes) = to;
      expect(_from(address), onePane, reason: '$address, one pane');
      expect(
        _from(address, twoPanes: true),
        twoPanes,
        reason: '$address, two panes',
      );
    });
  });

  test('and that is where it stays, or the router would go round in '
      'circles', () {
    spelled.forEach((address, to) {
      final (onePane, twoPanes) = to;
      expect(_from(onePane ?? address), isNull, reason: '$address, one pane');
      expect(
        _from(twoPanes ?? address, twoPanes: true),
        isNull,
        reason: '$address, two panes',
      );
    });
  });

  test('a place comes back as it was after both turns', () {
    for (final place in _places) {
      final onePane = '/settings/$place';
      final twoPanes = _from(onePane, twoPanes: true);
      expect(_from(twoPanes!), onePane);
    }
  });

  test('an address with a page stays as it is', () {
    for (final address in [
      '/settings/general',
      '/settings/app/developer',
      '/settings/app/developer/logs',
      '/settings/general?from=somewhere',
      // A letter written as an escape is the letter.
      '/settings/app/%64eveloper',
    ]) {
      expect(_from(address), isNull, reason: address);
    }
  });

  test('one without a page leads to the nearest above it, or to the list', () {
    const leads = {
      '/settings/nothing': '/settings',
      '/settings/nothing/developer': '/settings',
      '/settings/app/nothing': '/settings/app',
      '/settings/app/nothing/logs': '/settings/app',
      '/settings/app/developer/nothing': '/settings/app/developer',
    };
    leads.forEach((address, to) => expect(_from(address), to, reason: address));
  });

  test('what no place can be called ends the address, and so does a fourth '
      'part', () {
    const leads = {
      '/settings/General': '/settings',
      '/settings/app/%FF': '/settings/app',
      '/settings/app//developer': '/settings/app',
      '/settings/app/': '/settings/app',
      '/settings/app/developer/logs/more': '/settings/app/developer/logs',
      '/settings//app': '/settings',
      '/settings/': '/settings',
    };
    leads.forEach((address, to) => expect(_from(address), to, reason: address));
  });

  test('anywhere else, and at the list, there is nothing to look up', () {
    for (final address in [
      '/settings',
      '/settings?from=somewhere',
      '/settings?at=',
      '/settings?at=%FF',
      '/settingsomething/app',
      '/home',
      '/home/grid?provider=x',
      '/title',
      '/',
      '',
    ]) {
      for (final twoPanes in [false, true]) {
        expect(
          _withoutTree(address, twoPanes: twoPanes),
          isNull,
          reason: address,
        );
      }
    }
  });

  // The developer page and the extension pages had addresses of their own before
  // Settings was a tree. A link that somebody kept still opens them, and so does
  // a page that comes back after an update.
  const moved = {
    '/settings/dev-play': 'app/developer',
    '/settings/dev-play/nothing': 'app/developer',
    '/settings/extensions': 'skystream',
    '/settings/extensions/': 'skystream',
    '/settings/extensions/nothing': 'skystream',
    '/settings/extensions/skystream': 'skystream',
    '/settings/extensions/cloudstream': 'cloudstream',
    '/settings/extensions/nuvio': 'nuvio',
    '/settings/extensions/stremio': 'stremio',
    '/settings/extensions/stremio/nothing/more': 'stremio',
  };

  test('an old address leads to the place that its page has now', () {
    moved.forEach((address, place) {
      expect(
        settingsLocation(
          Uri.parse(address),
          twoPanes: false,
          nearest: (asked) => asked,
        ),
        '/settings/$place',
        reason: address,
      );
      expect(
        settingsLocation(
          Uri.parse(address),
          twoPanes: false,
          nearest: (_) => null,
        ),
        '/settings',
        reason: '$address, on a device without the page',
      );
      expect(
        appSettings.find(SettingsPlace.tryParse(place)!),
        isNotNull,
        reason: 'the app has $place',
      );
    });
  });

  test('no section has the name of an old address, which would hide it', () {
    expect([
      for (final section in appSettings.groups.expand((g) => g)) section.id,
    ], isNot(anyOf(contains('dev-play'), contains('extensions'))));
  });
}
