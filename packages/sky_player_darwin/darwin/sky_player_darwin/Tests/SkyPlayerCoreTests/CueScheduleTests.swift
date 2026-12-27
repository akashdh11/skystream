import XCTest

@testable import SkyPlayerCore

final class CueScheduleTests: XCTestCase {
  private func cue(_ id: Int, _ start: Double, _ end: Double) -> SkyCue {
    SkyCue(id: id, start: start, end: end, spans: [SkyCueSpan("cue \(id)")])
  }

  private func schedule(_ first: [SkyCue], second: [SkyCue]? = nil, delay: Double = 0) -> CueSchedule {
    var schedule = CueSchedule()
    schedule.replace(first)
    schedule.replaceSecond(second)
    schedule.delay = delay
    return schedule
  }

  private func ids(_ lines: CueSchedule.Lines) -> [[Int]?] { [lines.first.map(\.id), lines.second?.map(\.id)] }

  func testItShowsWhatTheClockSays() {
    var schedule = schedule([cue(1, 1, 3), cue(2, 5, 7)])
    for (time, shown) in [(0.5, []), (1.0, [1]), (2.9, [1]), (3.0, []), (5.1, [2]), (7.0, [])] {
      XCTAssertEqual(ids(schedule.look(at: time)), [shown, nil], "at \(time)")
    }
  }

  func testNoSecondTrackIsNotTheSameAsNoLineOfIt() {
    var one = schedule([cue(1, 1, 3)])
    XCTAssertNil(one.look(at: 2).second)
    one.replaceSecond([cue(1, 5, 6)])
    XCTAssertEqual(one.look(at: 2).second, [])
    XCTAssertEqual(ids(one.look(at: 5)), [[], [1]])
    one.replaceSecond(nil)
    XCTAssertNil(one.look(at: 5.5).second)
  }

  func testADelayMovesBothTracksLaterAndANegativeOneEarlier() {
    var late = schedule([cue(1, 10, 12)], second: [cue(2, 10, 12)], delay: 2)
    XCTAssertEqual(ids(late.look(at: 11.9)), [[], []])
    XCTAssertEqual(ids(late.look(at: 12)), [[1], [2]])
    XCTAssertEqual(ids(late.look(at: 14)), [[], []])
    var early = schedule([cue(1, 10, 12)], delay: -2)
    XCTAssertEqual(ids(early.look(at: 8)), [[1], nil])
    XCTAssertEqual(ids(early.look(at: 10)), [[], nil])
  }

  /// The clock speaks four times a second or more. Nobody needs a timer but for a change that is due before its next word.
  func testTheTimerIsOnlyForAChangeThatIsNear() throws {
    let table: [(time: Double, rate: Double, delay: Double, wait: Double?)] = [
      (0.5, 1, 0, nil), (0.76, 1, 0, 0.24), (0.9, 1, 0, 0.1), (0.9, 2, 0, 0.05), (0.6, 2, 0, 0.2), (0.55, 1, 0, nil),
      (0.85, 0.25, 0, nil), (0.95, 0.25, 0, 0.2), (2.9, 1, 2, 0.1), (3.1, 1, 0, nil), (2.9, 1, 0, 0.1),
    ]
    for row in table {
      var schedule = schedule([cue(1, 1, 3)], delay: row.delay)
      _ = schedule.look(at: row.time)
      let wait = schedule.wait(from: row.time, at: row.rate)
      XCTAssertEqual(wait == nil, row.wait == nil, "\(row)")
      if let wait, let wanted = row.wait { XCTAssertEqual(wait, wanted, accuracy: 0.0001, "\(row)") }
    }
    var second = schedule([cue(1, 1, 3)], second: [cue(1, 0.6, 3)])
    _ = second.look(at: 0.5)
    XCTAssertEqual(try XCTUnwrap(second.wait(from: 0.5, at: 1)), 0.1, accuracy: 0.0001)
    XCTAssertNil(CueSchedule().wait(from: 0, at: 1))
  }

  /// Between two words of the clock the film has moved on.
  func testTheTimerCountsFromWhereTheFilmIsByNow() throws {
    var schedule = schedule([cue(1, 1, 3)])
    _ = schedule.look(at: 0.8)
    XCTAssertEqual(try XCTUnwrap(schedule.wait(from: 0.88, at: 2)), 0.06, accuracy: 0.0001)
    XCTAssertEqual(try XCTUnwrap(schedule.wait(from: 1.1, at: 1)), 0, accuracy: 0.0001)
  }

  /// The timer goes by a guess, and the clock's next word may be some milliseconds behind it.
  func testALittleStepBackTakesNoLineAway() {
    var schedule = schedule([cue(1, 1, 3)])
    XCTAssertEqual(ids(schedule.look(at: 1.0)), [[1], nil])
    XCTAssertEqual(ids(schedule.look(at: 0.97)), [[1], nil])
    XCTAssertNil(schedule.wait(from: 0.97, at: 1), "it would count to the line that shows already")
    XCTAssertEqual(ids(schedule.look(at: 3.0)), [[], nil])
    XCTAssertEqual(ids(schedule.look(at: 2.8)), [[], nil])
    // Further back it is another place.
    XCTAssertEqual(ids(schedule.look(at: 2.0)), [[1], nil])
    XCTAssertEqual(ids(schedule.look(at: 0.2)), [[], nil])
  }

  func testAfterASeekNothingShowsUntilTheNextLookAndEveryStepCounts() {
    var schedule = schedule([cue(1, 1, 3), cue(2, 3, 5)], second: [cue(3, 1, 5)])
    _ = schedule.look(at: 3.1)
    schedule.jump()
    XCTAssertEqual(ids(schedule.lines), [[], []])
    XCTAssertNil(schedule.wait(from: 3.1, at: 1))
    // A seek by a fifth of a second is one too.
    XCTAssertEqual(ids(schedule.look(at: 2.9)), [[1], [3]])
  }

  /// The engine adds cues while the film stands, and the viewer moves the delay in a pause.
  func testANewListAndANewDelayShowAtOnceAtTheSameTime() {
    var schedule = schedule([])
    _ = schedule.look(at: 2)
    schedule.replace([cue(1, 1, 3)])
    XCTAssertEqual(ids(schedule.lines), [[1], nil])
    schedule.delay = 1.5
    XCTAssertEqual(ids(schedule.lines), [[], nil])
    schedule.delay = 0
    XCTAssertEqual(ids(schedule.lines), [[1], nil])
    // Before the first look nobody knows the time.
    schedule.jump()
    schedule.replace([cue(2, 0, 9)])
    XCTAssertEqual(ids(schedule.lines), [[], nil])
  }

  func testWhatHasNoTextIsNotForTheApp() {
    var schedule = schedule([SkyCue(id: 1, start: 0, end: 9, spans: []), cue(2, 0, 9)], second: [])
    let lines = schedule.look(at: 1)
    XCTAssertEqual(ids(lines), [[1, 2], []])
    XCTAssertEqual(ids(lines.spoken), [[2], []])
  }

  func testAClockWithoutATimeChangesNothing() {
    var schedule = schedule([cue(1, 1, 3)])
    _ = schedule.look(at: 2)
    XCTAssertEqual(ids(schedule.look(at: .nan)), [[1], nil])
    XCTAssertEqual(ids(schedule.look(at: .infinity)), [[1], nil])
  }
}
