// The logo of an extension or an add-on: where its ink is like the ground it lies on,
// it brings another. Black on nothing is lost on a dark tile, white on nothing on the
// white fill of a TV's row in focus.
//
// Real decoding runs inside `runAsync`. Every picture is drawn here.
import 'dart:ui' as ui;

import 'package:file/file.dart' show File;
import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show
        BaseCacheManager,
        FileInfo,
        FileResponse,
        FileSource,
        MemoryCacheSystem;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show NfArtwork, NfArtworkScope, NfColors, PassThroughArtworkUrlResolver;
import 'package:skystream/common/widgets/logo_picture.dart';

import '../../support/app_golden.dart';

const Color _black = Color(0xFF000000);
const Color _white = Color(0xFFFFFFFF);

/// Pictures by address.
final class _Logos extends Fake implements BaseCacheManager {
  _Logos(this._files);

  final Map<String, File> _files;

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) => Stream.value(
    FileInfo(_files[url]!, FileSource.Cache, DateTime.utc(2100), url),
  );

  @override
  Future<void> removeFile(String key) async {}
}

/// A square logo: a bar of [ink] across the middle, over [ground] where there is one.
Future<File> _logo(WidgetTester tester, Color ink, {Color? ground}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  if (ground != null) {
    canvas.drawRect(const Rect.fromLTWH(0, 0, 96, 96), Paint()..color = ground);
  }
  canvas.drawRect(const Rect.fromLTWH(0, 32, 96, 32), Paint()..color = ink);
  final drawn = recorder.endRecording();
  final file = await tester.runAsync(() async {
    final picture = await drawn.toImage(96, 96);
    final bytes = await picture.toByteData(format: ui.ImageByteFormat.png);
    picture.dispose();
    final file = await MemoryCacheSystem().createFile('logo.png');
    file.writeAsBytesSync(bytes!.buffer.asUint8List());
    return file;
  });
  drawn.dispose();
  return file!;
}

void main() {
  setUpAll(loadAppTestFonts);

  /// The ground under the logo at [url], once it has been read: null for none.
  Future<Color?> groundOf(
    WidgetTester tester,
    Map<String, File> files,
    String url, {
    required bool onWhite,
  }) async {
    await pumpAppScreen(
      tester,
      NfArtworkScope(
        resolver: const PassThroughArtworkUrlResolver(),
        cacheManager: _Logos(files),
        child: Center(
          child: IconTheme.merge(
            data: IconThemeData(color: onWhite ? _black : _white),
            child: SizedBox.square(
              dimension: 44,
              child: LogoPicture(
                url,
                key: ValueKey((url, onWhite)),
                onFailed: () => fail('$url was not shown'),
              ),
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byType(NfArtwork), findsOneWidget);
    final color = tester
        .widget<ColoredBox>(
          find
              .descendant(
                of: find.byType(LogoPicture),
                matching: find.byType(ColoredBox),
              )
              .first,
        )
        .color;
    return color.a == 0 ? null : color;
  }

  testWidgets(
    'dark ink on nothing gets a light ground on a dark tile, light ink a '
    'dark one on a white row, and what is seen as it is gets none',
    (tester) async {
      final files = {
        'https://img.test/dark.png': await _logo(tester, _black),
        'https://img.test/light.png': await _logo(tester, _white),
        'https://img.test/own.png': await _logo(
          tester,
          _white,
          ground: const Color(0xFF101010),
        ),
      };
      const colors = NfColors();
      for (final (name, onWhite, ground) in [
        ('dark', false, colors.text1),
        ('dark', true, null),
        ('light', false, null),
        ('light', true, colors.surface4),
        ('own', false, null),
        ('own', true, null),
      ]) {
        expect(
          await groundOf(
            tester,
            files,
            'https://img.test/$name.png',
            onWhite: onWhite,
          ),
          ground,
          reason: '$name, on white: $onWhite',
        );
      }
    },
  );
}
