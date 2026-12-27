import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

void main() {
  for (final MapEntry(key: text, value: safe) in {
    'Unable to connect to https://a.example/t0ken/1.ts?key=1':
        'Unable to connect to https://…',
    // An apostrophe and a slash are allowed in more places than one thinks.
    "http://me:wo/rd@b.example/it's/t0ken gave 403": 'http://… gave 403',
    r'{"url":"HTTPS:\/\/c.example\/t0ken","code":404}':
        r'{"url":"HTTPS:\/\/…","code":404}',
    '<a href="rtsp://d.example/t0ken">d</a>': '<a href="rtsp://…">d</a>',
    'smb://nas/t0ken and file:///t0ken': 'smb://… and file://…',
    'HTTP 403: Forbidden': 'HTTP 403: Forbidden',
    'at a.b.C.open(C.kt:12) // no address':
        'at a.b.C.open(C.kt:12) // no address',
    '': '',
  }.entries) {
    test('"$text" becomes "$safe"', () => expect(withoutAddresses(text), safe));
  }
}
