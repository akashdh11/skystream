/// What the player's engine and the downloads need from the `Info.plist` of the
/// iOS and the macOS app. Nothing fails to build without these, so nobody would
/// notice before a film does (the README of packages/sky_player_darwin).
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/remote/domain/nearby.dart';

/// The entries of an `Info.plist`: text, true or false, a list or a map each.
Map<String, Object?> _plist(String path) {
  final text = File(path).readAsStringSync();
  final marks = RegExp(r'<(/?[a-z]+/?)>([^<]*)')
      .allMatches(text.substring(text.indexOf('<dict>')))
      .map((mark) => (mark[1]!, mark[2]!))
      .iterator;
  marks.moveNext();
  return _value(marks)! as Map<String, Object?>;
}

/// The value whose opening mark [marks] stands on. Leaves it on its last one.
Object? _value(Iterator<(String, String)> marks) {
  final (kind, words) = marks.current;
  switch (kind) {
    case 'dict':
      final map = <String, Object?>{};
      while (marks.moveNext() && marks.current.$1 != '/dict') {
        final key = marks.current.$2;
        // Its closing mark, and the value's opening one.
        marks
          ..moveNext()
          ..moveNext();
        map[key] = _value(marks);
      }
      return map;
    case 'array':
      final list = <Object?>[];
      while (marks.moveNext() && marks.current.$1 != '/array') {
        list.add(_value(marks));
      }
      return list;
    case 'true/' || 'false/':
      return kind == 'true/';
    default:
      marks.moveNext();
      return words;
  }
}

void main() {
  final ios = _plist('ios/Runner/Info.plist');
  final macos = _plist('macos/Runner/Info.plist');

  test('iOS lets the sound go on behind the app and with the screen locked', () {
    // Without `audio` there is no picture-in-picture either. The others are the
    // downloads'.
    expect(
      ios['UIBackgroundModes'],
      unorderedEquals(['audio', 'fetch', 'processing', 'remote-notification']),
    );
  });

  // The system puts its question without a reason else, and "Don't Allow" is
  // the likely answer. The person can choose any of the three for downloads.
  for (final folder in [
    'DownloadsFolder',
    'RemovableVolumes',
    'NetworkVolumes',
  ]) {
    test('macOS says why it asks for files: $folder', () {
      final words = macos['NS${folder}UsageDescription'];
      expect(words, isA<String>());
      expect(words, contains('downloads'));
    });
  }

  for (final (name, plist) in [('iOS', ios), ('macOS', macos)]) {
    test('$name: http:// plays from every host', () {
      // Alone, NSAllowsArbitraryLoads covers this device and the home network
      // too. Beside a second key such as NSAllowsLocalNetworking the system no
      // longer looks at it: http:// films, downloads and site checks from
      // everywhere else would be refused.
      expect(plist['NSAppTransportSecurity'], {'NSAllowsArbitraryLoads': true});
    });

    test('$name says why it asks for the local network', () {
      final words = plist['NSLocalNetworkUsageDescription'];
      expect(words, isA<String>());
      expect((words! as String).trim(), isNotEmpty);
      expect(words, contains('server'));
      expect(words, contains('remote'));
    });

    test('$name names the service that the phone remote looks for', () {
      // The system refuses the search and the announcement else.
      expect(plist['NSBonjourServices'], [kRemoteService]);
    });
  }
}
