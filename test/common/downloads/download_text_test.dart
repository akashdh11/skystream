// Plan 5B, 5B-R18: one wording for each size, speed, time and reason of a
// download, in Library, on a title's page and in the dialogs.
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show DownloadProblem;
import 'package:skystream/common/downloads/download_text.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:skystream/l10n/generated/app_localizations_ar.dart';

import '../../support/drawn_order.dart';

/// "of", "about" and "min", as Arabic says them.
const _of = '\u0645\u0646', _about = '\u0646\u062D\u0648', _min = '\u062F';

/// Arabic with words of its own round the sizes, whatever its file has today.
class _Arabic extends AppLocalizationsAr {
  @override
  String libraryArrived(String received, String total) =>
      '$received $_of $total';

  @override
  String libraryArrivedAbout(String received, String total) =>
      '$received $_of $_about $total';

  @override
  String librarySizeGb(String size) => '$size GB';

  @override
  String librarySizeMb(String size) => '$size MB';

  @override
  String librarySizeAbout(String size) => '$_about $size';

  @override
  String librarySpeedMb(String size) => '$size MB/s';

  @override
  String libraryTimeMinutes(String minutes) => '$minutes $_min';
}

final _en = lookupAppLocalizations(const Locale('en'));

void main() {
  test('a size', () {
    expect(
      {
        for (final bytes in [0, 1, 850000000, 999600000, 1420000000])
          bytes: _en.downloadSize(bytes),
      },
      {
        0: '0 MB',
        1: '1 MB',
        850000000: '850 MB',
        999600000: '1.0 GB',
        1420000000: '1.4 GB',
      },
    );
  });

  test('in a language that goes from right to left each number stays with its '
      'unit', () {
    final arabic = lookupAppLocalizations(const Locale('ar'));
    String inOrder(String text) => '\u2068$text\u2069';
    final size = inOrder(arabic.librarySizeGb('1.4'));
    expect(arabic.downloadSize(1420000000), size);
    expect(
      arabic.downloadSize(1420000000, isGuess: true),
      inOrder(arabic.librarySizeAbout(size)),
    );
    // Not the two as one: that would go from left to right.
    final half = inOrder(arabic.librarySizeMb('500'));
    expect(
      arabic.downloadArrived(500000000, 1420000000),
      arabic.libraryArrived(half, size),
    );
    expect(
      arabic.downloadArrived(500000000, 1420000000, isGuess: true),
      arabic.libraryArrivedAbout(half, size),
    );
    expect(
      arabic.downloadSpeed(3200000),
      inOrder(arabic.librarySpeedMb('3.2')),
    );

    expect(_en.downloadArrived(500000000, 1420000000), '500 MB / 1.4 GB');
    expect(
      _en.downloadArrived(500000000, 1420000000, isGuess: true),
      '500 MB / about 1.4 GB',
    );
    expect(_en.downloadArrived(500000000, null, isGuess: true), '500 MB');
    expect(_en.downloadSize(1420000000, isGuess: true), 'About 1.4 GB');
  });

  testWidgets('and somebody who reads from right to left meets what has '
      'arrived before all of it', (tester) async {
    final arabic = _Arabic();
    Future<List<String>> drawn(String text, List<String> parts) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.rtl,
          child: Center(child: Text(text)),
        ),
      );
      return fromTheRight(
        tester.renderObject<RenderParagraph>(find.byType(RichText)),
        parts,
      );
    }

    final left = arabic.downloadTimeLeft(const Duration(minutes: 4));
    expect(
      await drawn(
        [
          arabic.downloadArrived(800000000, 6400000000),
          arabic.downloadSpeed(3200000),
          left,
        ].join(' · '),
        ['800', 'MB', _of, '6.4', 'GB', '3.2', 'MB/s', left],
      ),
      ['MB', '800', _of, 'GB', '6.4', 'MB/s', '3.2', left],
    );
    expect(
      await drawn(
        arabic.downloadArrived(800000000, 6400000000, isGuess: true),
        ['800', 'MB', _about, '6.4', 'GB'],
      ),
      ['MB', '800', _about, 'GB', '6.4'],
    );
    expect(
      await drawn(arabic.downloadSize(6400000000, isGuess: true), [
        _about,
        '6.4',
        'GB',
      ]),
      [_about, 'GB', '6.4'],
    );
  });

  test('a speed', () {
    expect(
      {
        for (final speed in [0, 640000, 999700, 3240000, 9960000, 18400000])
          speed: _en.downloadSpeed(speed),
      },
      {
        0: '0 KB/s',
        640000: '640 KB/s',
        999700: '1.0 MB/s',
        3240000: '3.2 MB/s',
        9960000: '10 MB/s',
        18400000: '18 MB/s',
      },
    );
  });

  test('the time left, no more exactly than anybody can tell', () {
    expect(
      [
        for (final left in const [
          Duration(seconds: 59),
          Duration(minutes: 4, seconds: 40),
          Duration(minutes: 60),
          Duration(minutes: 72),
        ])
          _en.downloadTimeLeft(left),
      ],
      ['Under a minute', '4 min', '1 h 0 min', '1 h 12 min'],
    );
  });

  test('percent never says more than is true', () {
    expect(
      [
        _en.downloadPercent(0, 7),
        _en.downloadPercent(999999, 1000000),
        _en.downloadPercent(7, 7),
        _en.downloadPercent(9, 7),
      ],
      ['0%', '99%', '100%', '100%'],
    );
  });

  test('a name is cut where it would fill the screen, between whole letters, '
      'and keeps its sentence in order', () {
    expect(_en.downloadNameInText('  '), '');
    expect(_en.downloadNameInText(' दंगल '), '\u2068दंगल\u2069');
    final long = _en.downloadNameInText('कि' * 300);
    expect(long, '\u2068${'कि' * 120}…\u2069');
    expect(_en.downloadNameInText('कि' * 9, most: 3), '\u2068किकिकि…\u2069');
    expect(cutName(' Dune  Part Two ', 5), 'Dune…');
    expect(cutName('Dune', 4), 'Dune');
  });

  test('every reason has words, in every language', () {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);
      for (final problem in DownloadProblem.values) {
        expect(
          downloadProblemText(l10n, problem),
          isNot(anyOf(isEmpty, endsWith('.'))),
          reason: '$locale $problem',
        );
        expect(downloadWaitText(l10n, problem), isNotEmpty);
      }
    }
    expect(
      downloadProblemText(_en, DownloadProblem.tooLarge),
      "This drive can't hold files over 4 GB",
    );
    expect(
      downloadWaitText(_en, DownloadProblem.noNetwork),
      'No connection. It goes on by itself.',
    );
    expect(downloadWaitText(_en, null), 'It goes on by itself.');
  });
}
