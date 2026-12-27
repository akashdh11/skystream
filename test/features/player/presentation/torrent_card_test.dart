// The card of a torrent: what it says of it, and that it is in nobody's way.
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_test/sky_test.dart' show skipGoldens;
import 'package:skystream/core/models/torrent_status.dart';
import 'package:skystream/features/player/application/player_ui_controller.dart'
    show ChromeMode;
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/screen/torrent_card.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart';
import 'package:skystream/features/player/presentation/view_models/torrent_stats.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../../support/app_golden.dart' show loadAppTestFonts;
import '../support/drawn_text.dart';

const _mb = 1000 * 1000;

TorrentStatus _status({
  int loaded = 412 * _mb,
  int size = 1200 * _mb,
  double speed = 6.4 * _mb,
}) => TorrentStatus(
  title: 'Harbour Lights 1080p',
  status: 'Torrent working',
  downloadSpeed: speed,
  uploadSpeed: 0,
  seeds: 142,
  peers: 180,
  totalSize: size,
  bytesRead: 3 * _mb,
  loadedBytes: loaded,
  data: const {},
);

final _card = find.byKey(PlayerKeys.torrentStatsCard);

Future<void> _show(
  WidgetTester tester,
  TorrentStatus status, {
  DeviceClass device = DeviceClass.phone,
  Size window = const Size(844, 390),
  Locale locale = const Locale('en'),
  double textScale = 1,
  VoidCallback? onTouch,
  ValueListenable<ChromeMode>? mode,
}) async {
  tester.view
    ..physicalSize = window
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: MediaQuery.withClampedTextScaling(
        minScaleFactor: textScale,
        maxScaleFactor: textScale,
        child: ColoredBox(
          color: const Color(0xFF808080),
          child: Stack(
            fit: StackFit.expand,
            children: [
              GestureDetector(onTap: onTouch),
              TorrentCard(
                device: device,
                stats: TorrentStats.of(status),
                mode: mode,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

void main() {
  // As wide as the viewer's text is.
  setUpAll(loadAppTestFonts);

  test('what is there and how much of it go by the same count', () {
    final stats = TorrentStats.of(_status());
    expect(stats.speed, '6.4 MB/s');
    expect(stats.peers, '142 / 180');
    expect(stats.amount, '412.0 MB / 1.2 GB');
    expect(stats.percent, '34%');
  });

  test('a torrent whose size nobody knows yet has no share', () {
    final stats = TorrentStats.of(_status(size: 0));
    expect(stats.amount, '412.0 MB');
    expect(stats.share, isNull);
    expect(stats.percent, isNull);
  });

  test('more than all of it is all of it', () {
    final stats = TorrentStats.of(_status(loaded: 1300 * _mb));
    expect(stats.share, 1);
    expect(stats.percent, '100%');
  });

  test('is equal by value', () {
    expect(TorrentStats.of(_status()), TorrentStats.of(_status()));
    expect(
      TorrentStats.of(_status()),
      isNot(TorrentStats.of(_status(speed: 0))),
    );
  });

  testWidgets('says it in words, and takes no touch', (tester) async {
    final semantics = tester.ensureSemantics();
    var touched = 0;
    await _show(tester, _status(), onTouch: () => touched++);
    for (final text in [
      'Harbour Lights 1080p',
      '6.4 MB/s',
      '142 / 180',
      '412.0 MB / 1.2 GB',
      '34%',
    ]) {
      expect(find.text(text), findsOneWidget);
    }
    expect(find.text('Torrent working'), findsNothing);
    expect(find.bySemanticsLabel('Torrent stats'), findsOneWidget);
    await tester.tapAt(tester.getCenter(_card));
    expect(touched, 1);
    semantics.dispose();
  });

  testWidgets('fits, on every device and with the largest type', (
    tester,
  ) async {
    for (final (device, window) in const [
      (DeviceClass.phone, Size(320, 568)),
      (DeviceClass.phone, Size(844, 390)),
      (DeviceClass.tv, Size(960, 540)),
      (DeviceClass.desktop, Size(640, 400)),
    ]) {
      for (final locale in const ['en', 'hi', 'kn', 'ar']) {
        await _show(
          tester,
          _status(),
          device: device,
          window: window,
          locale: Locale(locale),
          textScale: 2,
        );
        expect(tester.takeException(), isNull, reason: '$device $locale');
        final card = tester.getRect(_card);
        expect(card.left, greaterThanOrEqualTo(0));
        expect(card.right, lessThanOrEqualTo(window.width));
      }
    }
  });

  testWidgets('with the largest type every number is whole', (tester) async {
    await _show(
      tester,
      _status(speed: 12.4 * _mb),
      window: const Size(360, 780),
      textScale: 2,
    );
    for (final text in ['12.4 MB/s', '142 / 180', '412.0 MB / 1.2 GB', '34%']) {
      expect(
        tester.renderObject<RenderParagraph>(find.text(text)).didExceedMaxLines,
        isFalse,
        reason: text,
      );
    }
  });

  testWidgets('on a phone it gives way to the discs while those are up', (
    tester,
  ) async {
    // How far right its left edge is, and whether it is there beside the discs.
    for (final (window, scale, beside) in const [
      (Size(568, 320), 1.0, false),
      (Size(640, 360), 1.0, false),
      (Size(740, 360), 1.0, false),
      (Size(800, 360), 1.0, false),
      (Size(844, 390), 1.0, true),
      (Size(915, 412), 2.0, true),
      (Size(360, 780), 1.0, true),
      (Size(360, 780), 2.0, true),
    ]) {
      for (final language in const ['en', 'ar']) {
        final mode = ValueNotifier(ChromeMode.full);
        await _show(
          tester,
          _status(),
          window: window,
          textScale: scale,
          locale: Locale(language),
          mode: mode,
        );
        final why = '$window at $scale, $language';
        expect(_card, beside ? findsOneWidget : findsNothing, reason: why);
        if (beside) {
          final metrics = PlayerMetrics(
            device: DeviceClass.phone,
            window: window,
          );
          for (final disc in metrics.discs) {
            expect(tester.getRect(_card).overlaps(disc), isFalse, reason: why);
          }
        }
        mode.value = ChromeMode.hidden;
        await tester.pump();
        expect(_card, findsOneWidget, reason: why);
        await tester.pumpWidget(const SizedBox());
      }
    }
  });

  testWidgets('in Arabic its figures are read from left to right', (
    tester,
  ) async {
    await _show(tester, _status(), locale: const Locale('ar'));
    for (final figure in [
      '6.4 MB/s',
      '142 / 180',
      '412.0 MB / 1.2 GB',
      '34%',
    ]) {
      expect(drawnText(tester, find.textContaining(figure)), figure);
    }
  });

  testWidgets('golden: it looks like this', skip: skipGoldens, (tester) async {
    for (final (device, window) in const [
      (DeviceClass.phone, Size(844, 390)),
      (DeviceClass.tv, Size(960, 540)),
    ]) {
      await _show(tester, _status(), device: device, window: window);
      await expectLater(
        find.byType(TorrentCard),
        matchesGoldenFile('goldens/player_torrent_${device.name}.png'),
      );
    }
  });
}
