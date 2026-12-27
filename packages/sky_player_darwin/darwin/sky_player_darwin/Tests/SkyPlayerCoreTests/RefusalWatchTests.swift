import XCTest

@testable import SkyPlayerCore

final class RefusalWatchTests: XCTestCase {
  /// The server refuses from the second 0 until `ends`. The engine's reader finds out as it does: at once, and again as
  /// soon as it begins anew. Answers when it was told to begin again, and when the watch gave up.
  private func story(until ends: Double, loaded: Double, isStanding: @escaping (Double) -> Bool = { _ in false })
    -> (asked: [Double], gaveUp: Double?)
  {
    var watch = RefusalWatch()
    var (asked, end, now) = ([Double](), loaded, 0.0)
    watch.refused(bufferEnd: end, now: 0)
    while now < 120 {
      now += 0.25
      switch watch.look(bufferEnd: end, isStanding: isStanding(now), now: now) {
      case .nothing: break
      case .giveUp: return (asked, now)
      case .askAgain:
        asked.append(now)
        if now < ends { watch.refused(bufferEnd: end, now: now) } else { end += 60 }
      }
    }
    return (asked, nil)
  }

  /// The engine lets go of the source about 13 s behind a refusal, so each word has to come before that.
  func testWhileWhatIsLoadedPlaysTheServerIsAskedThreeTimesMore() {
    let (asked, gaveUp) = story(until: 27, loaded: 300)
    XCTAssertEqual(asked, [9, 18, 27])
    XCTAssertNil(gaveUp)
  }

  /// To a fourth word the engine ends the film at once, and to none ten seconds later. Then the player opens it anew.
  func testTheEngineGetsNoFourthWord() {
    let (asked, gaveUp) = story(until: .infinity, loaded: 300)
    XCTAssertEqual(asked, [9, 18, 27])
    XCTAssertNil(gaveUp)
  }

  /// The reader may have had 30 seconds in hand when it was refused, and they are made into segments after that.
  func testWhatItHadBeforeTheRefusalIsNoNewPart() {
    var watch = RefusalWatch()
    watch.refused(bufferEnd: 40, now: 0)
    var (asked, now) = ([Double](), 0.0)
    while now < 60 {
      now += 0.5
      guard watch.look(bufferEnd: 70, isStanding: false, now: now) == .askAgain else { continue }
      asked.append(now)
      watch.refused(bufferEnd: 70, now: now)
    }
    XCTAssertEqual(asked, [9, 18, 27])
  }

  /// A jump within what is loaded takes a moment, and that is no reason to give the film up.
  func testAJumpInTheMeantimeEndsNothing() {
    let (asked, gaveUp) = story(until: .infinity, loaded: 300) {
      (13.0...14.5).contains($0) || (16.0...17.5).contains($0)
    }
    XCTAssertEqual(asked, [9, 18, 27])
    XCTAssertNil(gaveUp)
  }

  /// A link that has run out is refused for good, and the viewer waits.
  func testWhereThePictureStandsTheServerIsAskedOnceMore() {
    let (asked, gaveUp) = story(until: .infinity, loaded: 10) { _ in true }
    XCTAssertEqual(asked, [5])
    XCTAssertEqual(gaveUp, 9)
  }

  func testAPictureThatStandsLaterDoesntWaitAgain() {
    let (asked, gaveUp) = story(until: .infinity, loaded: 20) { $0 > 20 }
    XCTAssertEqual(asked, [9, 18])
    XCTAssertEqual(gaveUp, 24.25)
  }

  func testOnceItIsLetInNothingIsLeftOfIt() {
    let (asked, gaveUp) = story(until: 4, loaded: 10) { _ in true }
    XCTAssertEqual(asked, [5])
    XCTAssertNil(gaveUp)
  }

  /// Its reader asks three times by itself.
  func testAServerThatRefusesOnceIsNobodysTrouble() {
    var watch = RefusalWatch()
    watch.refused(bufferEnd: 10, now: 0)
    XCTAssertEqual(watch.look(bufferEnd: 40, isStanding: false, now: 3), .nothing)
    // The word that the headers are new costs nothing then.
    XCTAssertEqual(watch.look(bufferEnd: 60, isStanding: false, now: 9), .askAgain)
    XCTAssertEqual(watch.look(bufferEnd: 90, isStanding: true, now: 12), .nothing)
    XCTAssertEqual(watch.look(bufferEnd: 90, isStanding: true, now: 60), .nothing)
  }

  func testAFilmThatGoesOnMayBeRefusedAgainLater() {
    var watch = RefusalWatch()
    var now = 0.0
    for round in 0..<8 {
      watch.refused(bufferEnd: Double(round * 100), now: now)
      XCTAssertEqual(watch.look(bufferEnd: Double(round * 100), isStanding: false, now: now + 9), .askAgain, "\(round)")
      now += 15
    }
  }

  func testWithoutARefusalItSaysNothing() {
    var watch = RefusalWatch()
    XCTAssertEqual(watch.look(bufferEnd: 0, isStanding: true, now: 100), .nothing)
  }
}
