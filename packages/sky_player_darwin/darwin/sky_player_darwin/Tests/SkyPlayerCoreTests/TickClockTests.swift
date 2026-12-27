import XCTest

@testable import SkyPlayerCore

final class TickClockTests: XCTestCase {
  /// Ticks of a film whose AVPlayer counts from 100, each as much later as `delays` says.
  private func clock(from first: Double, delays: [Double]) -> TickClock {
    var clock = TickClock()
    for (i, delay) in delays.enumerated() {
      let time = first + Double(i) / 10
      clock.hear(time, player: 100 + time + delay)
    }
    return clock
  }

  func testAPlaceThatTheEngineSaidLongAgo() {
    let clock = clock(from: 40, delays: [0.02, 0.01, 0.05])
    // The main thread was busy for 1.3 s behind the last tick.
    XCTAssertEqual(clock.place(40.2, player: 141.5, isOne: false, length: 600), 41.49, accuracy: 0.001)
    // And between two ticks.
    XCTAssertEqual(clock.place(40.2, player: 140.26, isOne: false, length: 600), 40.25, accuracy: 0.001)
  }

  func testATickThatCameLateCountsForNothing() {
    let clock = clock(from: 40, delays: [0.01, 0.9, 0.8])
    XCTAssertEqual(clock.place(40.2, player: 141, isOne: false, length: 600), 40.99, accuracy: 0.001)
  }

  func testItKnowsWhenTheTwoComeApart() {
    var clock = clock(from: 40, delays: Array(repeating: 0, count: 10))
    // The engine counts AVPlayer's time otherwise from here on: a second later both are known again.
    for i in 1...10 { clock.hear(41 + Double(i) / 10, player: 144 + Double(i) / 10) }
    XCTAssertEqual(clock.place(42, player: 145.5, isOne: false, length: 600), 42.5, accuracy: 0.001)
    // The other way round it is known at once.
    clock.hear(42.1, player: 142.1)
    XCTAssertEqual(clock.place(42.1, player: 142.2, isOne: false, length: 600), 42.2, accuracy: 0.001)
  }

  /// The engine's own clock starts 0.25 s behind the word, and stands before the place until then.
  func testAClockThatHasNotStartedYet() {
    var clock = TickClock()
    clock.hear(60, player: 59.85, before: 60)
    XCTAssertEqual(clock.place(60, player: 59.95, isOne: false, length: 600), 60, "it goes nowhere yet")
    clock.hear(60.1, player: 59.9, before: 60)
    clock.hear(60.3, player: 60.3, before: 60.1)
    XCTAssertEqual(clock.place(60.3, player: 60.5, isOne: false, length: 600), 60.5, accuracy: 0.001)
    // Paused, it says the same again and again.
    clock.hear(60.3, player: 60.1, before: 60.3)
    XCTAssertEqual(clock.place(60.3, player: 61.3, isOne: false, length: 600), 61.3, accuracy: 0.001)
  }

  func testWhereBothAreOneItNeedsNoTick() {
    let clock = TickClock()
    XCTAssertEqual(clock.place(60, player: 61.3, isOne: true, length: 600), 61.3)
    XCTAssertEqual(clock.place(60, player: 61.3, isOne: false, length: 600), 60, "nobody knows how far they are apart")
  }

  func testWhatCannotBeIsNotSaid() {
    let clock = TickClock()
    for player in [59.7, 0, 65.1, .nan, .infinity] {
      XCTAssertEqual(clock.place(60, player: player, isOne: true, length: 600), 60, "\(player)")
    }
    XCTAssertEqual(clock.place(599.5, player: 600.4, isOne: true, length: 600), 600, "a film has an end")
    XCTAssertEqual(clock.place(600.2, player: 600.4, isOne: true, length: 600), 600.2)
    XCTAssertEqual(clock.place(60, player: 61.3, isOne: true, length: 0), 61.3, "nobody knows the length yet")
  }

  func testAnotherPlaceBeginsAnew() {
    var clock = clock(from: 40, delays: [0])
    clock.hear(41, player: .nan)
    XCTAssertEqual(clock.place(41, player: 141.2, isOne: false, length: 600), 41.2, accuracy: 0.001)
    clock.forget()
    XCTAssertEqual(clock.place(41, player: 141.2, isOne: false, length: 600), 41)
  }
}
