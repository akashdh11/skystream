import Foundation
import XCTest

@testable import SkyPlayerCore

final class FallbackBudgetTests: XCTestCase {
  private static let film = "https://film.example/film"

  private func source(
    _ type: SkySource.MediaType = .progressive, _ address: String = film, kind: SkySource.Kind = .remote,
    headers: [String: String] = [:], keys: [String: String] = [:]
  ) -> SkySource {
    SkySource(kind: kind, url: URL(string: address)!, mediaType: type, headers: headers, clearKeys: keys)
  }

  /// What the first failure of an open leads to.
  private func next(
    after kind: SkyFailureKind, http: Int? = nil, of source: SkySource, on route: SkyRoute?, hasBeenReady: Bool = false,
    onlyAetherMinds: Bool = false
  ) -> RouteDecision? {
    var budget = FallbackBudget()
    return budget.take(
      after: SkyFailure(kind: kind, message: "", httpStatus: http), of: source, on: route, hasBeenReady: hasBeenReady,
      onlyAetherMinds: onlyAetherMinds)
  }

  /// Nil is AetherEngine before it has picked a route.
  private let aetherRoutes: [SkyRoute?] = [nil, .aetherLoopback, .aetherBypass, .aetherSoftware, .aetherAudio]

  func testWhatAetherEngineCantPlayIsTriedOnMpv() {
    let kinds: [(SkyFailureKind, beforeItPlayed: Bool, since: Bool)] = [
      // Once it has played, it is a file that is cut off. mpv would find the same end.
      (.source, true, false),
      (.decoder, true, true),
      (.unsupported, true, true),
      // Those would fail on mpv the same way.
      (.network, false, false),
      (.wholeFileOnly, false, false),
      (.expired, false, false),
      (.drm, false, false),
      (.unknown, false, false),
    ]
    XCTAssertEqual(kinds.count, SkyFailureKind.allCases.count)
    for route in aetherRoutes {
      for (kind, before, since) in kinds {
        let name = "\(kind) on \(route?.rawValue ?? "no route yet")"
        XCTAssertEqual(next(after: kind, of: source(), on: route), before ? .mpv(.fallback) : nil, name)
        XCTAssertEqual(
          next(after: kind, of: source(), on: route, hasBeenReady: true), since ? .mpv(.fallback) : nil,
          "\(name), after it played")
      }
    }
  }

  /// A full disk: mpv keeps its buffer in memory. Ranges that a server makes up: mpv finds its way in what it gets.
  func testWhatOnlyAetherEngineMindsIsTriedOnMpvAtAnyTime() {
    for route in aetherRoutes {
      for hasBeenReady in [false, true] {
        XCTAssertEqual(
          next(after: .unknown, of: source(), on: route, hasBeenReady: hasBeenReady, onlyAetherMinds: true),
          .mpv(.fallback))
      }
    }
  }

  func testATorrentAndALocalFileMayFallBackToo() {
    let torrent = source(.progressive, "http://127.0.0.1:8090/stream", kind: .torrent)
    XCTAssertEqual(next(after: .decoder, of: torrent, on: .aetherLoopback), .mpv(.fallback))
    let file = source(.progressive, "file:///film.mkv", kind: .local)
    XCTAssertEqual(next(after: .source, of: file, on: .aetherLoopback), .mpv(.fallback))
    let manifest = source(.dash, "file:///film.mpd", kind: .local)
    XCTAssertEqual(next(after: .source, of: manifest, on: .mpv), .aether(hls: false))
  }

  /// AetherEngine keeps a credential from every host but the source's own, and mpv sends it everywhere.
  func testAHostThatMissedACredentialIsAskedAgainThroughMpv() {
    let refusals: [(SkyFailureKind, http: Int?, headers: [String], isTriedAgain: Bool)] = [
      (.expired, 403, ["Cookie"], true),
      (.network, 401, ["Cookie"], true),
      (.network, 401, ["Authorization"], true),
      (.expired, 403, ["authorization", "Referer"], true),
      // AetherEngine sends any other header everywhere too.
      (.expired, 403, ["Referer"], false),
      (.network, 401, ["User-Agent"], false),
      // It says something else than "you may not".
      (.expired, 410, ["Cookie"], false),
      (.network, 404, ["Cookie"], false),
      (.network, 503, ["Cookie"], false),
      (.network, nil, ["Cookie"], false),
      (.expired, nil, ["Cookie"], false),
    ]
    for (kind, http, headers, isTriedAgain) in refusals {
      let film = source(headers: Dictionary(uniqueKeysWithValues: headers.map { ($0, "1") }))
      let name = "\(kind) \(http ?? 0) with \(headers)"
      for route in aetherRoutes {
        // On the bypass AVPlayer has sent it already.
        XCTAssertEqual(
          next(after: kind, http: http, of: film, on: route),
          isTriedAgain && route != .aetherBypass ? .mpv(.fallback) : nil, "\(name) on \(route?.rawValue ?? "none yet")")
        // Once it has played, the address has run out.
        XCTAssertNil(next(after: kind, http: http, of: film, on: route, hasBeenReady: true), "\(name), after it played")
      }
    }
    let torrent = source(.progressive, "http://127.0.0.1:8090/stream", kind: .torrent, headers: ["Cookie": "1"])
    XCTAssertNil(next(after: .expired, http: 403, of: torrent, on: .aetherLoopback), "a header that never went out")
  }

  func testEveryCredentialIsWorthASecondTry() {
    let names = [
      "Authorization", "Proxy-Authorization", "Cookie", "X-Emby-Token", "X-Emby-Authorization", "X-MediaBrowser-Token",
      "X-Plex-Token", "X-Api-Key", "Api-Key", "X-Profile-Token",
    ]
    for name in names {
      let film = source(headers: [name: "1"])
      XCTAssertEqual(next(after: .expired, http: 403, of: film, on: .aetherLoopback), .mpv(.fallback), name)
    }
  }

  /// The router's word is the last one, whoever asks.
  func testWhatTheRouterRefusesGoesToNoEngine() {
    let refused = [
      source(.progressive, "file:///film.mkv"), source(.progressive, "edl://film.mkv"),
      source(.hls, "ftp://a.example/a"),
    ]
    for source in refused {
      for kind in SkyFailureKind.allCases {
        for route in aetherRoutes + [.mpv] {
          XCTAssertNil(next(after: kind, of: source, on: route, onlyAetherMinds: true), "\(kind) \(source.url)")
        }
      }
    }
  }

  /// Extensions name types wrongly.
  func testWhatMpvDoesntKnowAsDashOpensOnAetherEngine() {
    XCTAssertEqual(next(after: .source, of: source(.dash), on: .mpv), .aether(hls: false))
    // The name sent these to mpv. Their type may be right.
    let named = "https://film.example/film.mpd"
    XCTAssertEqual(next(after: .source, of: source(.progressive, named), on: .mpv), .aether(hls: false))
    XCTAssertEqual(next(after: .source, of: source(.hls, named), on: .mpv), .aether(hls: true))
  }

  func testNothingElseGoesFromMpvToAetherEngine() {
    let dash = source(.dash)
    for kind in SkyFailureKind.allCases where kind != .source {
      XCTAssertNil(next(after: kind, of: dash, on: .mpv), "\(kind)")
      XCTAssertNil(next(after: kind, of: dash, on: .mpv, onlyAetherMinds: true), "\(kind)")
    }
    XCTAssertNil(next(after: .expired, http: 403, of: source(.dash, headers: ["Cookie": "1"]), on: .mpv))
    XCTAssertNil(next(after: .source, of: dash, on: .mpv, hasBeenReady: true), "it was DASH")
    XCTAssertNil(next(after: .source, of: source(.dash, keys: ["id": "made up"]), on: .mpv), "it has a key")
    XCTAssertNil(next(after: .source, of: source(.hls, keys: ["id": "made up"]), on: .mpv), "it has a key")
    XCTAssertNil(next(after: .source, of: source(.dash, "rtmp://live.example/a"), on: .mpv), "a live protocol")
    XCTAssertNil(next(after: .source, of: source(.progressive), on: .mpv), "it went to mpv for another reason")
  }

  func testAnOpenChangesItsEngineOnceInAll() {
    let decoder = SkyFailure(kind: .decoder, message: "")
    let unknownFormat = SkyFailure(kind: .source, message: "")

    var toMpv = FallbackBudget()
    XCTAssertEqual(
      toMpv.take(after: decoder, of: source(), on: .aetherLoopback, hasBeenReady: false, onlyAetherMinds: false),
      .mpv(.fallback))
    XCTAssertNil(
      toMpv.take(after: decoder, of: source(), on: .aetherLoopback, hasBeenReady: false, onlyAetherMinds: false))
    XCTAssertNil(
      toMpv.take(after: unknownFormat, of: source(.dash), on: .mpv, hasBeenReady: false, onlyAetherMinds: false))

    var toAether = FallbackBudget()
    XCTAssertEqual(
      toAether.take(after: unknownFormat, of: source(.dash), on: .mpv, hasBeenReady: false, onlyAetherMinds: false),
      .aether(hls: false))
    XCTAssertNil(
      toAether.take(after: decoder, of: source(.dash), on: .aetherLoopback, hasBeenReady: false, onlyAetherMinds: true))
  }

  func testAFailureThatChangesNothingCostsNothing() {
    var budget = FallbackBudget()
    let network = SkyFailure(kind: .network, message: "")
    let decoder = SkyFailure(kind: .decoder, message: "")
    XCTAssertNil(
      budget.take(after: network, of: source(), on: .aetherLoopback, hasBeenReady: true, onlyAetherMinds: false))
    XCTAssertEqual(
      budget.take(after: decoder, of: source(), on: .aetherLoopback, hasBeenReady: true, onlyAetherMinds: false),
      .mpv(.fallback))
  }
}
