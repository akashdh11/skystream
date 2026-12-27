import Foundation
import XCTest

@testable import SkyPlayerCore

final class RouterTests: XCTestCase {
  private func source(
    _ address: String, _ type: SkySource.MediaType = .progressive, _ kind: SkySource.Kind = .remote, keys: Int = 0,
    drm: SkySource.Drm = .none
  ) -> SkySource {
    let clearKeys = Dictionary(uniqueKeysWithValues: (0..<keys).map { ("id \($0)", "made up") })
    return SkySource(kind: kind, url: URL(string: address)!, mediaType: type, clearKeys: clearKeys, drm: drm)
  }

  /// The decision in two words, so that a table of them can be read.
  private func decide(_ source: SkySource, ffmpeg: String = "8.1.4") -> String {
    var facts = SkyBuildFacts.planned
    facts.mpvFfmpegVersion = ffmpeg
    switch Router.decide(source, facts: facts) {
    case .aether(let hls): return hls ? "aether hls" : "aether file"
    case .mpv(let reason): return "mpv \(reason)"
    case .refused(let failure): return "refused \(failure.kind)"
    }
  }

  func testTheTypeAndTheNameDecideBetweenTheEngines() {
    let cases: [(String, SkySource.MediaType, String)] = [
      ("https://a.example/film.mkv", .progressive, "aether file"),
      ("https://a.example/list.m3u8", .hls, "aether hls"),
      ("https://a.example/play?id=1", .hls, "aether hls"),
      ("https://a.example/play?id=1", .dash, "mpv dash"),
      ("https://a.example/film.mpd", .dash, "mpv dash"),
      // Typed wrongly, but the name tells.
      ("https://a.example/film.mpd", .progressive, "mpv dash"),
      ("https://a.example/film.mpd?a=1#b", .hls, "mpv dash"),
      ("HTTPS://A.EXAMPLE/FILM.MPD", .progressive, "mpv dash"),
      ("https://a.example/film.%6Dpd", .progressive, "mpv dash"),
      // Only the end of the path counts.
      ("https://a.example/film.mpd.mp4", .progressive, "aether file"),
      ("https://a.example/film.mkv?next=film.mpd", .progressive, "aether file"),
      ("https://film.mpd/film.mkv", .progressive, "aether file"),
      ("https://a.example/list.m3u8", .progressive, "aether hls"),
      ("https://a.example/LIST.M3U8?a=1", .progressive, "aether hls"),
      ("https://a.example/list.m3u8", .dash, "mpv dash"),
      ("https://a.example/list.m3u", .progressive, "aether file"),
    ]
    for (address, type, decision) in cases {
      XCTAssertEqual(decide(source(address, type)), decision, "\(type) \(address)")
    }
  }

  func testATorrentAndALocalFileGoTheSameWays() {
    XCTAssertEqual(decide(source("http://127.0.0.1:8090/stream?index=1", .progressive, .torrent)), "aether file")
    XCTAssertEqual(decide(source("file:///film.mkv", .progressive, .local)), "aether file")
    XCTAssertEqual(decide(source("FILE:///film.mkv", .progressive, .local)), "aether file")
    XCTAssertEqual(decide(source("file:///film.mpd", .progressive, .local)), "mpv dash")
  }

  /// A stranger's link must not name a file on this device.
  func testOnlyALocalSourceNamesAFile() {
    for address in ["file:///film.mkv", "FILE:///film.mkv", "file://localhost/film.mpd"] {
      XCTAssertEqual(decide(source(address, .progressive, .remote)), "refused unsupported", address)
      XCTAssertEqual(decide(source(address, .dash, .torrent)), "refused unsupported", address)
    }
  }

  func testTheLiveProtocolsGoToMpvWhateverTheirType() {
    let schemes = [
      "rtmp", "rtmpe", "rtmps", "rtmpt", "rtmpte", "rtmpts", "rtsp", "rtsps", "mms", "rtp", "udp", "RTMP", "Udp",
    ]
    for scheme in schemes {
      for type in [SkySource.MediaType.hls, .dash, .progressive] {
        XCTAssertEqual(decide(source("\(scheme)://live.example:1234/a", type)), "mpv liveScheme", "\(type) \(scheme)")
      }
    }
    // They need no host: the last two play what arrives at this device.
    for address in ["udp://@239.0.0.1:1234", "udp://@:1234", "rtp://:5004"] {
      XCTAssertEqual(decide(source(address)), "mpv liveScheme", address)
    }
  }

  func testAnyOtherAddressIsRefusedBeforeAnEngineSeesIt() {
    let addresses = [
      "ftp://a.example/film.mkv", "smb://a.example/film.mkv", "content://a.example/film", "data:video/mp4;base64,AA",
      "edl://film.mkv", "lavf://film.mkv", "av://lavfi/testsrc", "memory://film", "concat:film.mkv", "fd://3",
      // Our libmpv is built without it.
      "srt://live.example:1234",
      "crypto:https://a.example/film.mkv", "subfile:film.mkv", "javascript:film", "//a.example/film.mkv", "film.mkv",
      // Without a host.
      "http:///film.mkv", "https:film.mkv", "http://:80/film.mkv",
      // Without the "//" mpv takes an address for a file's name.
      "rtmp:film", "udp:/film.ts", "RTP:film",
    ]
    for address in addresses {
      for type in [SkySource.MediaType.hls, .dash, .progressive] {
        XCTAssertEqual(decide(source(address, type)), "refused unsupported", "\(type) \(address)")
      }
      XCTAssertEqual(decide(source(address, .progressive, .local)), "refused unsupported", "local \(address)")
    }
  }

  func testProtectionDecidesBeforeTheType() {
    let cases: [(drm: SkySource.Drm, keys: Int, type: SkySource.MediaType, old: String, new: String)] = [
      // With FFmpeg before 8.1, and since.
      (.widevine, 0, .dash, "refused drm", "refused drm"),
      (.widevine, 0, .hls, "refused drm", "refused drm"),
      (.widevine, 1, .progressive, "refused drm", "refused drm"),
      (.clearKey, 1, .dash, "mpv dash", "mpv dash"),
      (.clearKey, 1, .progressive, "mpv clearKey", "mpv clearKey"),
      (.clearKey, 1, .hls, "mpv clearKey", "mpv clearKey"),
      (.none, 1, .progressive, "mpv clearKey", "mpv clearKey"),
      // Never opened with one key of several.
      (.clearKey, 2, .dash, "refused drm", "mpv dash"),
      (.clearKey, 2, .progressive, "refused drm", "mpv clearKey"),
      (.none, 3, .hls, "refused drm", "mpv clearKey"),
      // No key, so nothing mpv is needed for. AetherEngine says it when a film is encrypted.
      (.clearKey, 0, .progressive, "aether file", "aether file"),
      (.clearKey, 0, .hls, "aether hls", "aether hls"),
    ]
    for (drm, keys, type, old, new) in cases {
      let film = source("https://a.example/film", type, keys: keys, drm: drm)
      XCTAssertEqual(decide(film, ffmpeg: "8.0.1"), old, "\(drm), \(keys) keys, \(type), before 8.1")
      XCTAssertEqual(decide(film, ffmpeg: "8.1.4"), new, "\(drm), \(keys) keys, \(type), since 8.1")
    }
    XCTAssertEqual(decide(source("ftp://a.example/film", .dash, drm: .widevine)), "refused unsupported")
  }

  func testARefusalSaysNothingOfTheAddress() {
    for source in [source("odd://private.example/private"), source("https://private.example/private", drm: .widevine)] {
      guard case .refused(let failure) = Router.decide(source, facts: .planned) else {
        XCTFail("it was not refused")
        continue
      }
      XCTAssertFalse(failure.message.isEmpty)
      XCTAssertFalse(failure.message.contains("private") || failure.message.contains("odd"))
      XCTAssertFalse(failure.recoverable)
      XCTAssertNil(failure.httpStatus)
    }
  }

  func testTheExpectedRouteIsTheOneThatWillPlayIt() {
    let cases: [(SkySource, SkyRoute?)] = [
      (source("https://a.example/list.m3u8", .hls), .aetherBypass),
      (source("https://a.example/film.mkv"), .aetherLoopback),
      (source("https://a.example/film.mpd"), .mpv),
      (source("rtmp://live.example/a"), .mpv),
      (source("odd://a.example/a"), nil),
      (source("https://a.example/film", .dash, drm: .widevine), nil),
    ]
    for (source, route) in cases {
      XCTAssertEqual(Router.decide(source, facts: .planned).route, route, "\(source.mediaType) \(source.url)")
    }
  }
}
