import Foundation
import XCTest

@testable import SkyPlayerCore

final class SkyRequestsTests: XCTestCase {
  func testTheRoutesAreTheNamesTheContractGives() {
    XCTAssertEqual(
      SkyRoute.allCases.map(\.rawValue), ["aether.loopback", "aether.bypass", "aether.software", "aether.audio", "mpv"])
  }

  /// However a line prints a source, its address, headers and keys stay out of the log.
  func testASourceNeverPrintsWhatIsPrivate() throws {
    let subtitle = SkySubtitle(
      url: try XCTUnwrap(URL(string: "https://subs.example/private.srt")), headers: ["Authorization": "private"],
      language: "en", label: "private")
    let source = SkySource(
      url: try XCTUnwrap(URL(string: "https://film.example/private.m3u8?token=private")), mediaType: .hls,
      headers: ["Cookie": "private"], clearKeys: ["private": "private"], subtitles: [subtitle])
    let budget = SkyBudget(
      maxBytes: 1, minBufferMs: 1, maxBufferMs: 1, startBufferMs: 1, afterRebufferMs: 1, backBufferMs: 1,
      diskCacheBytes: 0)
    let metadata = SkyMetadata(
      title: "private", artworkUrl: URL(string: "https://posters.example/private.jpg?token=private"))
    let request = SkyOpenRequest(source: source, budget: budget, metadata: metadata)

    for value in [source, subtitle, metadata, [source], [subtitle], request] as [Any] {
      var dumped = ""
      dump(value, to: &dumped)
      for text in ["\(value)", String(describing: value), String(reflecting: value), dumped] {
        XCTAssertFalse(text.contains("private"), "it printed something private")
        XCTAssertFalse(text.contains("example"), "it printed an address")
      }
    }
  }
}
