import Foundation
import XCTest

@testable import SkyPlayerCore

final class RequestHeadersTests: XCTestCase {
  private func source(
    _ headers: [String: String], _ address: String = "https://film.example/a", kind: SkySource.Kind = .remote
  ) -> SkySource {
    SkySource(kind: kind, url: URL(string: address)!, mediaType: .progressive, headers: headers)
  }

  func testAHeaderGoesOutUnlessHttpCantCarryItOrThePlayerSaysItItself() {
    let headers: [(name: String, value: String, goesOut: Bool)] = [
      ("Cookie", "a=1; b=2", true),
      ("Referer", "https://site.example/", true),
      ("User-Agent", "Player/1.0 (a, b)", true),
      ("X-Made-Up", "1", true),
      ("x_made.up~2", "1", true),
      // The player's own.
      ("Range", "bytes=5-", false),
      ("rANGE", "bytes=5-", false),
      ("If-Range", "1", false),
      ("If-Match", "1", false),
      ("if-none-match", "1", false),
      ("If-Modified-Since", "1", false),
      ("If-Unmodified-Since", "1", false),
      ("Host", "other.example", false),
      ("Content-Length", "1", false),
      ("Connection", "close", false),
      ("Accept-Encoding", "gzip", false),
      // What HTTP can't carry.
      ("", "1", false),
      (" X-A", "1", false),
      ("X A", "1", false),
      ("X:A", "1", false),
      ("X-A\r\nX-B", "1", false),
      ("X-Ä", "1", false),
      ("X-A", "1\r\nX-B: 2", false),
      ("X-A", "1\n2", false),
      ("X-A", "1\r2", false),
      ("X-A", "1\0", false),
      // What says nothing.
      ("X-A", "", false),
      ("X-A", " \t", false),
    ]
    for header in headers {
      XCTAssertEqual(
        RequestHeaders.fields(for: source([header.name: header.value])),
        header.goesOut ? [header.name: header.value] : [:], header.name.debugDescription)
    }
  }

  func testOneNameInTwoSpellingsGoesOutOnceAndItIsAlwaysTheSameOne() {
    XCTAssertEqual(RequestHeaders.fields(for: source(["Cookie": "1", "cookie": "2"])), ["cookie": "2"])
    XCTAssertEqual(RequestHeaders.fields(for: source(["COOKIE": "0", "cookie": "2", "Cookie": "1"])), ["cookie": "2"])
    XCTAssertEqual(
      RequestHeaders.fields(for: source(["Cookie": "1", "cookie": " "])), ["Cookie": "1"],
      "one without a value doesn't take the place of the other")
  }

  func testOnlyARemoteSourceOverHttpGetsHeaders() {
    let sources: [(address: String, kind: SkySource.Kind, getsThem: Bool)] = [
      ("http://film.example/a", .remote, true),
      ("HTTPS://film.example/a", .remote, true),
      ("http://127.0.0.1:8090/stream", .torrent, false),
      ("file:///a.mkv", .local, false),
      ("http://127.0.0.1:8090/a.mkv", .local, false),
      ("rtmp://live.example/a", .remote, false),
      ("udp://239.0.0.1:1234", .remote, false),
    ]
    for (address, kind, getsThem) in sources {
      let sent = RequestHeaders.fields(for: source(["Referer": "1"], address, kind: kind))
      XCTAssertEqual(sent, getsThem ? ["Referer": "1"] : [:], "\(kind) \(address)")
    }
  }

  func testASubtitleFileHasItsOwnHeadersThroughTheSameFilter() {
    let headers = ["Referer": "1", "Range": "bytes=5-", "Cookie": "1", "cookie": "2", "X-A": ""]
    let remote = SkySubtitle(url: URL(string: "https://subs.example/a.srt")!, headers: headers)
    XCTAssertEqual(RequestHeaders.fields(for: remote), ["Referer": "1", "cookie": "2"])
    let local = SkySubtitle(url: URL(string: "file:///a.srt")!, headers: headers)
    XCTAssertEqual(RequestHeaders.fields(for: local), [:])
  }

  func testTheTenHeadersAetherEngineKeepsToTheSourcesOwnHostAreCredentials() {
    let credentials = [
      "Authorization", "Proxy-Authorization", "Cookie", "X-Emby-Token", "X-Emby-Authorization", "X-MediaBrowser-Token",
      "X-Plex-Token", "X-Api-Key", "Api-Key", "X-Profile-Token",
    ]
    for name in credentials {
      for spelling in [name, name.lowercased(), name.uppercased()] {
        XCTAssertTrue(RequestHeaders.holdCredentials(for: source(["Referer": "1", spelling: "1"])), spelling)
      }
    }
    for name in ["Referer", "User-Agent", "Origin", "X-Made-Up", "Set-Cookie"] {
      XCTAssertFalse(RequestHeaders.holdCredentials(for: source([name: "1"])), name)
    }
  }

  func testACredentialThatStaysHereIsNone() {
    XCTAssertFalse(RequestHeaders.holdCredentials(for: source([:])))
    XCTAssertFalse(RequestHeaders.holdCredentials(for: source(["Cookie": " "])))
    XCTAssertFalse(
      RequestHeaders.holdCredentials(for: source(["Cookie": "1"], "http://127.0.0.1:8090/stream", kind: .torrent)))
  }
}
