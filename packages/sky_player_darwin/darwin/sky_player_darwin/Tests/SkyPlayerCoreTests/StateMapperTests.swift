import XCTest

@testable import SkyPlayerCore

final class StateMapperTests: XCTestCase {
  private typealias Phase = StateMapper.Phase

  /// The plan's table: (phase, this load's picture is up, before the open's first `ready`, after it). An engine that
  /// has just been told to load may still say `idle`.
  private let rows: [(Phase, Bool, SkyPlaybackState, SkyPlaybackState)] = [
    (.idle, false, .opening, .buffering), (.idle, true, .opening, .buffering),
    (.loading, false, .opening, .buffering), (.loading, true, .opening, .buffering),
    (.seeking, false, .opening, .buffering), (.seeking, true, .opening, .buffering),
    (.rebuffering, false, .opening, .buffering), (.rebuffering, true, .opening, .buffering),
    (.stalled, false, .opening, .buffering), (.stalled, true, .opening, .buffering),
    (.playing, false, .opening, .buffering), (.playing, true, .ready, .ready),
    (.paused, false, .opening, .buffering), (.paused, true, .ready, .ready),
    (.ended, false, .opening, .buffering), (.ended, true, .opening, .buffering),
    (.error, false, .opening, .buffering), (.error, true, .opening, .buffering),
  ]

  func testEachRowOfThePlansTable() {
    for (phase, picture, before, after) in rows {
      XCTAssertEqual(
        StateMapper.state(phase, hasBeenReady: false, pictureIsUp: picture), before, "\(phase) \(picture), before")
      XCTAssertEqual(
        StateMapper.state(phase, hasBeenReady: true, pictureIsUp: picture), after, "\(phase) \(picture), after")
    }
    XCTAssertEqual(rows.count, 2 * Phase.allCases.count, "a phase without a row")
  }

  /// Sound alone, or the app away: the engine never says "picture" there.
  func testWhereThereIsNoPictureNobodyWaitsForOne() {
    for phase in [Phase.playing, .paused] {
      XCTAssertEqual(StateMapper.state(phase, hasBeenReady: false, pictureIsUp: false, needsPicture: false), .ready)
    }
    XCTAssertEqual(
      StateMapper.state(.loading, hasBeenReady: false, pictureIsUp: false, needsPicture: false), .opening)
  }

  func testInsideOneOpenOpeningNeverComesBack() {
    for phase in Phase.allCases {
      for picture in [false, true] {
        for needs in [false, true] {
          XCTAssertNotEqual(
            StateMapper.state(phase, hasBeenReady: true, pictureIsUp: picture, needsPicture: needs), .opening)
        }
      }
    }
  }

  func testMpvsPhaseComesFromItsProperties() {
    typealias Mpv = StateMapper.MpvProperties
    let rows: [(String, Mpv, Phase)] = [
      ("before the file is loaded", Mpv(isLoaded: false, isCoreIdle: true), .loading),
      ("paused before it is loaded", Mpv(isLoaded: false, isPaused: true, isCoreIdle: true), .loading),
      ("playing", Mpv(isLoaded: true), .playing),
      ("paused", Mpv(isLoaded: true, isPaused: true, isCoreIdle: true), .paused),
      ("waiting for data", Mpv(isLoaded: true, isWaitingForData: true, isCoreIdle: true), .rebuffering),
      ("waiting, paused", Mpv(isLoaded: true, isWaitingForData: true, isPaused: true, isCoreIdle: true), .rebuffering),
      ("a seek", Mpv(isLoaded: true, isSeeking: true, isCoreIdle: true), .seeking),
      ("a seek while paused", Mpv(isLoaded: true, isSeeking: true, isPaused: true, isCoreIdle: true), .seeking),
      ("at what it takes for the end", Mpv(isLoaded: true, isCoreIdle: true), .rebuffering),
    ]
    for (name, mpv, phase) in rows { XCTAssertEqual(StateMapper.phase(mpv), phase, name) }
  }

  /// Its `eof-reached` also comes for a broken connection, so no property says "the end".
  func testNoPropertyOfMpvsMeansTheEnd() {
    for bits in 0..<32 {
      let mpv = StateMapper.MpvProperties(
        isLoaded: bits & 1 != 0, isSeeking: bits & 2 != 0, isWaitingForData: bits & 4 != 0, isPaused: bits & 8 != 0,
        isCoreIdle: bits & 16 != 0)
      XCTAssertFalse([.ended, .error, .idle].contains(StateMapper.phase(mpv)), "\(mpv)")
    }
  }
}
