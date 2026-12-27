import XCTest

@testable import SkyPlayerCore

/// The engine's events come in the orders that its source has for them (`AetherEngine.swift`, 7.85.0).
final class SeekLedgerTests: XCTestCase {
  private var ledger = SeekLedger()

  private func ask(_ number: Int) {
    XCTAssertNil(ledger.take(number))
    XCTAssertTrue(ledger.asks(number))
  }

  func testASeekIsOverWhenItHasLanded() {
    ask(1)
    XCTAssertNil(ledger.hear(.began, id: 10))
    XCTAssertTrue(ledger.isSeeking)
    XCTAssertEqual(ledger.hear(.landed, id: 10), 1)
    XCTAssertFalse(ledger.isSeeking)
    XCTAssertNil(ledger.returned(1))
  }

  func testTheNextSeekEndsTheOneBefore() {
    ask(1)
    _ = ledger.hear(.began, id: 10)
    XCTAssertEqual(ledger.take(2), 1)
    XCTAssertTrue(ledger.asks(2))
    XCTAssertNil(ledger.hear(.superseded, id: 10))
    XCTAssertNil(ledger.hear(.began, id: 11))
    XCTAssertNil(ledger.hear(.landed, id: 10))
    XCTAssertEqual(ledger.hear(.landed, id: 11), 2)
  }

  func testFiveInOneBreathAskTheEngineOnce() {
    XCTAssertNil(ledger.take(1))
    for number in 2...5 { XCTAssertEqual(ledger.take(number), number - 1) }
    XCTAssertEqual((1...5).filter { ledger.asks($0) }, [5])
  }

  func testARefusalAnswersToo() {
    ask(1)
    XCTAssertEqual(ledger.hear(.rejected, id: 10), 1)
    XCTAssertFalse(ledger.isSeeking)
  }

  /// A seek before the item is ready is put off, and comes back as another one.
  func testASeekThatIsPutOffGoesOnUnderAnotherId() {
    ask(1)
    XCTAssertNil(ledger.hear(.began, id: 10, isDeferred: true))
    XCTAssertNil(ledger.returned(1))
    XCTAssertNil(ledger.hear(.superseded, id: 10, isDeferred: true))
    XCTAssertNil(ledger.hear(.began, id: 11))
    XCTAssertEqual(ledger.hear(.landed, id: 11), 1)
  }

  func testASeekThatIsPutOffAndThenRefusedIsOver() {
    ask(1)
    _ = ledger.hear(.began, id: 10, isDeferred: true)
    _ = ledger.hear(.superseded, id: 10, isDeferred: true)
    XCTAssertEqual(ledger.hear(.rejected, id: 11), 1)
  }

  func testASeekOfSomebodyElseEndsOurs() {
    ask(1)
    _ = ledger.hear(.began, id: 10)
    XCTAssertEqual(ledger.hear(.superseded, id: 10), 1)
    XCTAssertNil(ledger.hear(.began, id: 11))
    XCTAssertNil(ledger.hear(.landed, id: 11))
  }

  func testWhatTheEngineSeeksByItselfIsNotOurs() {
    XCTAssertNil(ledger.hear(.began, id: 9))
    XCTAssertNil(ledger.take(1))
    // The engine hasn't been asked yet.
    XCTAssertNil(ledger.hear(.landed, id: 9))
    XCTAssertNil(ledger.hear(.rejected, id: 10))
    XCTAssertTrue(ledger.asks(1))
    XCTAssertNil(ledger.hear(.began, id: 11))
    XCTAssertEqual(ledger.hear(.landed, id: 11), 1)
  }

  func testACallThatComesBackWithoutAWordIsAnswered() {
    ask(1)
    XCTAssertEqual(ledger.returned(1), 1)
    ask(2)
    XCTAssertNil(ledger.returned(1))
    XCTAssertTrue(ledger.isSeeking)
  }

  func testAStalledSeekCanStillLand() {
    ask(1)
    _ = ledger.hear(.began, id: 10)
    XCTAssertNil(ledger.hear(.stalled, id: 10))
    XCTAssertNil(ledger.returned(1))
    XCTAssertNil(ledger.look(isSettled: false, now: 100))
    XCTAssertEqual(ledger.hear(.landed, id: 10), 1)
  }

  /// "Every seek gets its end", though the engine says none.
  func testASeekThatNeverLandsIsOverWhenTheEnginePlaysOn() {
    ask(1)
    _ = ledger.hear(.began, id: 10)
    XCTAssertNil(ledger.look(isSettled: true, now: 0), "The engine's call still runs")
    _ = ledger.hear(.stalled, id: 10)
    _ = ledger.returned(1)
    XCTAssertNil(ledger.look(isSettled: true, now: 1))
    XCTAssertNil(ledger.look(isSettled: true, now: 3.9))
    XCTAssertNil(ledger.look(isSettled: false, now: 4))
    XCTAssertNil(ledger.look(isSettled: true, now: 5))
    XCTAssertEqual(ledger.look(isSettled: true, now: 8.1), 1)
    XCTAssertNil(ledger.look(isSettled: true, now: 20))
  }

  func testANewLoadForgetsIt() {
    ask(1)
    _ = ledger.hear(.began, id: 10)
    ledger.forget()
    XCTAssertFalse(ledger.isSeeking)
    XCTAssertNil(ledger.hear(.landed, id: 10))
    XCTAssertNil(ledger.returned(1))
    XCTAssertFalse(ledger.asks(1))
  }
}
