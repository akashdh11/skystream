import XCTest

@testable import SkyPlayerCore

final class MpvMailboxTests: XCTestCase {
  func testWordsAreTakenOnceAndValuesStay() {
    let box = MpvMailbox { 0 }
    XCTAssertTrue(box.put([.started(1)], [("pause", .flag(true))], isUrgent: true))
    XCTAssertEqual(box.take(), MpvNews(words: [.started(1)], values: ["pause": .flag(true)]))
    XCTAssertEqual(box.take(), MpvNews(values: ["pause": .flag(true)]))
    _ = box.put([], [("pause", nil)], isUrgent: false)
    XCTAssertEqual(box.take(), MpvNews())
  }

  func testTheMainActorIsCalledOnceForAllThatComesUntilItHasAnswered() {
    let box = MpvMailbox()
    XCTAssertTrue(box.put([.loaded], [], isUrgent: true))
    XCTAssertFalse(box.put([.shows], [], isUrgent: true))
    XCTAssertEqual(box.take().words, [.loaded, .shows], "somebody looked before the call came through")
    XCTAssertFalse(box.put([.idle], [], isUrgent: true), "that call is still on its way")
    box.isAnswered()
    XCTAssertTrue(box.put([.seeks], [], isUrgent: true))
    XCTAssertEqual(box.take().words, [.idle, .seeks])
  }

  func testANumberCallsNobody() {
    let box = MpvMailbox()
    XCTAssertFalse(box.put([], [("time-pos", .number(1))], isUrgent: false))
    XCTAssertFalse(box.put([], [("time-pos", .number(2))], isUrgent: false))
    XCTAssertEqual(box.take().values["time-pos"]?.number, 2)
  }

  func testItCountsThePicturesSinceTheFirst() {
    let box = MpvMailbox()
    _ = box.put([], [("time-pos", .number(9)), ("pause", .flag(false))], isUrgent: false)
    XCTAssertEqual(box.take().pictures, 1)
    _ = box.put([.shows], [("time-pos", .number(20))], isUrgent: false)
    _ = box.put([], [("time-pos", .number(20.04))], isUrgent: false)
    XCTAssertEqual(box.take().pictures, 2)
    XCTAssertEqual(box.take().pictures, 2, "taking it changes nothing")
  }

  func testItKnowsHowOldThePlaceIs() {
    let clock = Hand()
    let box = MpvMailbox { clock.now }
    _ = box.put([.shows], [("time-pos", .number(1))], isUrgent: false)
    clock.now += 0.7
    XCTAssertEqual(box.take().age, 0, "the first picture may wait for its sound")
    _ = box.put([], [("time-pos", .number(1.04))], isUrgent: false)
    clock.now += 0.7
    XCTAssertEqual(box.take().age, 0.7, accuracy: 0.001)
    XCTAssertEqual(box.take().age, 0.7, accuracy: 0.001, "looking makes it no younger")
    _ = box.put([.seeks], [("demuxer-cache-state", .map([:])), ("duration", .number(9))], isUrgent: true)
    XCTAssertEqual(box.take().age, 0.7, accuracy: 0.001, "that is about something else")
    // It stood there, and moves from now on.
    for name in ["core-idle", "pause", "seeking"] {
      _ = box.put([], [(name, .flag(false))], isUrgent: true)
      XCTAssertEqual(box.take().age, 0, accuracy: 0.001, name)
      clock.now += 3
      XCTAssertEqual(box.take().age, 3, accuracy: 0.001, name)
    }
    _ = box.put([.shows], [], isUrgent: true)
    clock.now += 3
    XCTAssertEqual(box.take().age, 0, "and so may the one behind a seek")
  }

  private final class Hand: @unchecked Sendable { var now = 100.0 }

  func testNothingIsLostBetweenTwoThreads() {
    let box = MpvMailbox()
    let writer = expectation(description: "all written")
    DispatchQueue.global().async {
      for number in 0..<20_000 { _ = box.put([.started(Int64(number))], [], isUrgent: true) }
      writer.fulfill()
    }
    var heard: [MpvWord] = []
    while heard.count < 20_000 { heard += box.take().words }
    wait(for: [writer], timeout: 10)
    XCTAssertEqual(heard, (0..<20_000).map { .started($0) })
  }
}
