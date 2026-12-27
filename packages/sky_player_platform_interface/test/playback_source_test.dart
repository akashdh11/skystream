import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

void main() {
  test('remote sources compare by content', () {
    RemoteSource make() => RemoteSource(
      uri: Uri.parse('https://a/x.m3u8'),
      mediaType: MediaType.hls,
      headers: const {'Referer': 'https://a/', 'Cookie': 'sid=1'},
      clearKeys: {'aa' * 16: 'bb' * 16},
      subtitles: [
        ExternalSubtitle(uri: Uri.parse('https://a/en.srt'), language: 'en'),
      ],
    );
    expect(make(), make());
    expect(make().hashCode, make().hashCode);
    expect(make().copyWith(headers: {'Referer': 'https://b/'}), isNot(make()));
    expect(make().copyWith(isKnownFilm: true).isKnownFilm, isTrue);
    expect(make().copyWith(isKnownFilm: true), isNot(make()));
  });

  test('a remote source defaults to no DRM and no extras', () {
    final s = RemoteSource(
      uri: Uri.parse('https://a/x'),
      mediaType: MediaType.progressive,
    );
    expect(s.drm, DrmScheme.none);
    expect(s.headers, isEmpty);
    expect(s.clearKeys, isEmpty);
    expect(s.subtitles, isEmpty);
    expect(s.interceptorHandle, isNull);
    expect(s.isLiveHint, isNull);
    expect(s.isKnownFilm, isFalse);
  });

  test('torrent and local sources compare by address', () {
    expect(
      TorrentSource(Uri.parse('http://127.0.0.1:8090/stream')),
      TorrentSource(Uri.parse('http://127.0.0.1:8090/stream')),
    );
    expect(
      LocalSource(Uri.parse('file:///a.mkv')),
      isNot(LocalSource(Uri.parse('file:///b.mkv'))),
    );
  });

  test('every kind of source can come with subtitle files', () {
    final files = [ExternalSubtitle(uri: Uri.parse('https://a/en.srt'))];
    final torrent = Uri.parse('http://127.0.0.1:8090/stream');
    final file = Uri.parse('file:///a.mkv');
    expect(TorrentSource(torrent).subtitles, isEmpty);
    expect(TorrentSource(torrent, subtitles: files).subtitles, files);
    expect(
      TorrentSource(torrent, subtitles: files),
      isNot(TorrentSource(torrent)),
    );
    expect(LocalSource(file, subtitles: files).subtitles, files);
    expect(LocalSource(file, subtitles: files), isNot(LocalSource(file)));
  });

  test('subtitle style keeps its defaults and copies', () {
    const s = SubtitleStyle();
    expect(s.fontScale, 1.0);
    // A black box of 75 %, and no line round the letters.
    expect((s.edge, s.backgroundArgb), (SubtitleEdge.none, 0xBF000000));
    expect(s.assRendering, AssRendering.fileStyle);
    expect(s.copyWith(bold: true).bold, isTrue);
    expect(s.copyWith(bold: true), isNot(s));
  });
}
