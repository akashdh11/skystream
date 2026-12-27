// The part of a provider row that has its shape read (plan 3I, Task 3I-1a): it
// asks for the row's first poster once the row is built, as the poster card
// does, and hands on what that tells while the row is there.
//
// Every address is made up. Decoding runs in real time (`runAsync`).
import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show NfArtworkScope, PassThroughArtworkUrlResolver;
import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, ProviderTitle;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/row_shape.dart';
import 'package:skystream/common/widgets/row_shape_probe.dart';

const _tall = 'https://img.test/tall.png';
const _wide = 'https://img.test/wide.png';

BrowseItem _title(String poster, {Map<String, String>? headers}) => BrowseItem(
  title: 'One',
  target: const ProviderTitle(
    ExtensionId(ExtensionSystem.skystream, 'dev.skystream.shape'),
    'https://p.test/1',
  ),
  posterUrl: poster,
  artHeaders: headers,
);

/// A host whose pictures wait for [open], and which wants a [referer] when that
/// is set.
final class _Host extends Fake implements BaseCacheManager {
  _Host(this.files);

  final Map<String, FileInfo> files;
  final open = Completer<void>();
  String? referer;
  final asked = <({String url, Map<String, String>? headers})>[];

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) async* {
    asked.add((url: url, headers: headers));
    await open.future;
    if (referer != null && headers?['Referer'] != referer) {
      throw HttpExceptionWithStatus(403, 'no', uri: Uri.parse(url));
    }
    yield files[url]!;
  }
}

/// A host with [_tall] and [_wide], in memory.
Future<_Host> _host(WidgetTester tester) async {
  final files = <String, FileInfo>{};
  await tester.runAsync(() async {
    final folder = MemoryCacheSystem();
    for (final (url, width, height) in const [
      (_tall, 200, 300),
      (_wide, 320, 180),
    ]) {
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawPaint(ui.Paint());
      final image = await recorder.endRecording().toImage(width, height);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final file = await folder.createFile('${width}x$height.png');
      await file.writeAsBytes(bytes!.buffer.asUint8List());
      files[url] = FileInfo(file, FileSource.Cache, DateTime.utc(2100), url);
    }
  });
  return _Host(files);
}

/// A row whose shape [toJudge]'s poster tells.
Widget _row(
  _Host host, {
  required BrowseItem? Function() toJudge,
  required void Function(String, RowShape) onTold,
}) => MediaQuery(
  data: const MediaQueryData(devicePixelRatio: 2),
  child: NfArtworkScope(
    resolver: const PassThroughArtworkUrlResolver(),
    cacheManager: host,
    child: RowShapeProbe(
      toJudge: toJudge,
      size: const Size(120, 180),
      onTold: onTold,
      child: const SizedBox(),
    ),
  ),
);

/// Lets what is read land: until [done], or half a second.
Future<void> _land(WidgetTester tester, [bool Function()? done]) async {
  await tester.runAsync(() async {
    for (var turn = 0; turn < 50 && !(done?.call() ?? false); turn++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  });
  await tester.pump();
}

void main() {
  testWidgets('it asks once for the poster, with its headers, and hands its '
      'shape on', (tester) async {
    final host = await _host(tester)
      ..open.complete();
    final told = <(String, RowShape)>[];
    const headers = {'Referer': 'https://site.test/'};
    // A row is built with a title of its own each time, equal to the last.
    Widget row() => _row(
      host,
      toJudge: () => _title(_wide, headers: {...headers}),
      onTold: (picture, shape) => told.add((picture, shape)),
    );

    await tester.pumpWidget(row());
    await tester.pumpWidget(row());
    await _land(tester, () => told.isNotEmpty);

    expect(told, [(_wide, RowShape.wide)]);
    expect(host.asked, hasLength(1));
    expect(host.asked.single.headers, headers);
  });

  testWidgets('with nothing to judge it asks nothing', (tester) async {
    final host = await _host(tester);
    await tester.pumpWidget(
      _row(host, toJudge: () => null, onTold: (_, _) => fail('nothing asked')),
    );
    expect(host.asked, isEmpty);
  });

  testWidgets('a row that goes before the answer hands nothing on, and asks '
      'again when it is back', (tester) async {
    final host = await _host(tester);
    final told = <RowShape>[];
    Widget row() => _row(
      host,
      toJudge: () => _title(_tall),
      onTold: (_, shape) => told.add(shape),
    );

    await tester.pumpWidget(row());
    await tester.pumpWidget(const SizedBox());
    host.open.complete();
    await _land(tester);
    expect(told, isEmpty);

    await tester.pumpWidget(row());
    await _land(tester, () => told.isNotEmpty);
    expect(told, [RowShape.posters]);
  });

  testWidgets('a new first poster is asked for, and the answer of the old one '
      'is let go', (tester) async {
    final host = await _host(tester);
    final told = <(String, RowShape)>[];
    Widget row(String poster) => _row(
      host,
      toJudge: () => _title(poster),
      onTold: (picture, shape) => told.add((picture, shape)),
    );

    await tester.pumpWidget(row(_tall));
    await tester.pumpWidget(row(_wide));
    host.open.complete();
    await _land(tester, () => told.isNotEmpty);
    await _land(tester);

    expect(told, [(_wide, RowShape.wide)]);
  });

  testWidgets('a poster that its host refused is asked for again with the '
      'headers that come later', (tester) async {
    // The stored home keeps no header; the live answer brings them.
    final host = await _host(tester)
      ..open.complete()
      ..referer = 'https://site.test/';
    final told = <RowShape>[];
    Widget row(Map<String, String>? headers) => _row(
      host,
      toJudge: () => _title(_wide, headers: headers),
      onTold: (_, shape) => told.add(shape),
    );

    await tester.pumpWidget(row(null));
    await _land(tester);
    expect(told, isEmpty);

    await tester.pumpWidget(row(const {'Referer': 'https://site.test/'}));
    await _land(tester, () => told.isNotEmpty);
    expect(told, [RowShape.wide]);
  });
}
