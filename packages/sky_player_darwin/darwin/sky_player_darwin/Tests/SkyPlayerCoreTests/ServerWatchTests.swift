import XCTest

@testable import SkyPlayerCore

final class ServerWatchTests: XCTestCase {
  /// The reader is in trouble from the second 0 on. Answers when the server was asked, and what came of it when.
  private func story(
    until end: Double = 60, says answer: (Double) -> ServerWatch.Answer,
    isStanding: (Double) -> Bool = { _ in true }, isInTrouble: (Double) -> Bool = { _ in true }
  ) -> (asked: [Double], told: [Double], step: ServerWatch.Step, at: Double) {
    var watch = ServerWatch()
    var (asked, told, now) = ([Double](), [Double](), 0.0)
    while now < end {
      let isStanding = isStanding(now)
      if watch.look(isInTrouble: isInTrouble(now), isStanding: isStanding, wantsPlay: true, now: now) {
        asked.append(now)
        let step = watch.hears(answer(now), now: now)
        if step == .tell { told.append(now) } else if step != .nothing { return (asked, told, step, now) }
      }
      now += 0.25
    }
    return (asked, told, .nothing, end)
  }

  func testAFilmThatIsGoneIsGivenUpAtItsSecondNo() {
    let (asked, told, step, _) = story(says: { _ in .gone })
    XCTAssertEqual(asked, [0.5, 2.5])
    XCTAssertEqual(told, [0.5], "the app can look for another link at once")
    XCTAssertEqual(step, .giveUp)
  }

  /// Whatever stands between us and the server may send one for a moment.
  func testAPageInTheFilmsPlaceIsGivenUpAtTheThird() {
    let (asked, told, step, _) = story(says: { _ in .page })
    XCTAssertEqual(asked, [0.5, 2.5, 4.5])
    XCTAssertEqual(told, [0.5])
    XCTAssertEqual(step, .giveUp)
    let (_, _, back, _) = story(says: { $0 < 4 ? .page : .there }, isInTrouble: { $0 < 7 })
    XCTAssertEqual(back, .nothing)
  }

  /// What stands in front of a server that begins anew.
  func testOneNoAloneEndsNothing() {
    let (_, _, step, _) = story(says: { $0 < 2 ? .gone : .there }, isInTrouble: { $0 < 7 })
    XCTAssertEqual(step, .nothing)
  }

  /// The app has the time that is loaded to find another link. What it has heard then needs no second no.
  func testTheAppHearsThatItIsGoneWhileWhatIsLoadedPlays() {
    for (answer, asks) in [(.gone, [4, 40.5]), (.page, [4, 40.5, 42.5])] as [(ServerWatch.Answer, [Double])] {
      let (asked, told, step, _) = story(says: { _ in answer }, isStanding: { $0 >= 40 })
      XCTAssertEqual(asked, asks, "\(answer)")
      XCTAssertEqual(told, [4])
      XCTAssertEqual(step, .giveUp)
    }
  }

  /// The reader finds it by itself in most cases, and what is loaded plays meanwhile.
  func testWhileWhatIsLoadedPlaysTheServerIsHardlyAsked() {
    let (short, _, _, _) = story(says: { _ in .gone }, isStanding: { _ in false }, isInTrouble: { $0 < 4 })
    XCTAssertEqual(short, [])
    let (away, told, step, _) = story(until: 30, says: { _ in .away }, isStanding: { _ in false })
    XCTAssertEqual(away, [4, 12, 20, 28])
    XCTAssertEqual(told, [])
    XCTAssertEqual(step, .nothing)
    for answer in [.there, .other] as [ServerWatch.Answer] {
      let (asked, _, _, _) = story(says: { _ in answer }, isStanding: { $0 >= 40 })
      XCTAssertEqual(asked, [4, 40.5], "\(answer): once, and once more when the film stands")
    }
  }

  /// What it has said while the film played is no word about an outage in which the film stands.
  func testAnOutageCountsFromWhenTheFilmStands() {
    let (_, _, step, _) = story(says: { $0 < 30 ? .away : .there }, isStanding: { $0 >= 40 })
    XCTAssertEqual(step, .nothing)
  }

  func testNobodyAsksInAPause() {
    var watch = ServerWatch()
    for now in stride(from: 0, to: 60, by: 0.25) {
      XCTAssertFalse(watch.look(isInTrouble: true, isStanding: false, wantsPlay: false, now: now))
    }
  }

  func testAServerThatSaysSomethingElseIsAskedOnce() {
    let (asked, _, step, _) = story(says: { _ in .other })
    XCTAssertEqual(asked, [0.5])
    XCTAssertEqual(step, .nothing)
  }

  /// The reader's connection alone has broken. It has a new one before a film could be opened.
  func testOneThatWasThereAllTheTimeIsLeftToTheReader() {
    let (asked, _, step, _) = story(says: { _ in .there })
    XCTAssertEqual(asked, [0.5])
    XCTAssertEqual(step, .nothing)
  }

  func testOneThatIsAwayIsAskedEveryTwoSecondsAndTheFilmIsOpenedOnceItIsBack() {
    let (asked, _, step, at) = story(says: { $0 < 40 ? .away : .there })
    XCTAssertEqual(asked.count, 21)
    XCTAssertEqual(step, .openAgain)
    XCTAssertEqual(at, 40.5)
  }

  /// The reader asks after 1, 3 and 7 seconds.
  func testAShortOutageIsLeftToTheReader() {
    for away in [1.0, 2, 4, 6] {
      let next = [1.0, 3, 7].first { $0 > away }!
      let (_, _, step, _) = story(says: { $0 < away ? .away : .there }, isInTrouble: { $0 < next })
      XCTAssertEqual(step, .nothing, "\(away) seconds")
    }
  }

  /// The reader's own question may be on its way for as long.
  func testAServerThatIsOnlySlowGetsASecondQuestion() {
    let (asked, _, step, at) = story(says: { $0 < 9 ? .silent : .there })
    XCTAssertEqual(asked.suffix(2), [10.5, 12.5])
    XCTAssertEqual(step, .openAgain)
    XCTAssertEqual(at, 12.5)
  }

  func testItMayComeBackWithoutTheFilm() {
    let (_, _, step, at) = story(says: { $0 < 12 ? .away : .gone })
    XCTAssertEqual(step, .giveUp)
    XCTAssertEqual(at, 14.5)
  }

  func testAReaderThatFindsItsServerAgainEndsIt() {
    let (asked, _, step, _) = story(
      until: 20, says: { $0 < 2 ? .away : .there }, isInTrouble: { $0 < 1.5 || $0 >= 10 })
    XCTAssertEqual(asked, [0.5, 10.5])
    XCTAssertEqual(step, .nothing, "that it was away belongs to the trouble before")
    // It flickers: no more than one question in two seconds.
    let (often, _, _, _) = story(until: 12, says: { _ in .other }, isInTrouble: { Int($0 * 4) % 4 != 3 })
    XCTAssertLessThanOrEqual(often.count, 6)
  }

  func testWhoeverNoLongerWaitsLosesNothing() {
    for (before, first, answer, step) in [(.gone, .tell, .gone, .giveUp), (.away, .nothing, .there, .openAgain)]
      as [(ServerWatch.Answer, ServerWatch.Step, ServerWatch.Answer, ServerWatch.Step)]
    {
      var watch = ServerWatch()
      XCTAssertFalse(watch.look(isInTrouble: true, isStanding: true, wantsPlay: true, now: 0))
      XCTAssertTrue(watch.look(isInTrouble: true, isStanding: true, wantsPlay: true, now: 8))
      XCTAssertEqual(watch.hears(before, now: 8), first)
      XCTAssertTrue(watch.look(isInTrouble: true, isStanding: true, wantsPlay: true, now: 10))
      // The jump went back into what is loaded while the server thought.
      XCTAssertFalse(watch.look(isInTrouble: true, isStanding: false, wantsPlay: false, now: 11))
      XCTAssertEqual(watch.hears(answer, now: 11), .nothing)
      XCTAssertFalse(watch.look(isInTrouble: true, isStanding: true, wantsPlay: true, now: 17))
      XCTAssertTrue(watch.look(isInTrouble: true, isStanding: true, wantsPlay: true, now: 18))
      XCTAssertEqual(watch.hears(answer, now: 18), step)
    }
  }

  /// The app would look for another link, and might open a film anew that plays.
  func testANoThatComesTooLateIsNotTold() {
    for answer in [.gone, .page] as [ServerWatch.Answer] {
      var watch = ServerWatch()
      _ = watch.look(isInTrouble: true, isStanding: false, wantsPlay: true, now: 0)
      XCTAssertTrue(watch.look(isInTrouble: true, isStanding: false, wantsPlay: true, now: 4))
      XCTAssertFalse(watch.look(isInTrouble: false, isStanding: false, wantsPlay: true, now: 5))
      XCTAssertEqual(watch.hears(answer, now: 5), .nothing, "\(answer)")
    }
  }

  /// Nobody listens in a pause. Whoever goes on hears of it then, also if they have dragged the bar meanwhile.
  func testWhatNobodyHeardInAPauseIsToldLater() {
    for isDragged in [false, true] {
      var watch = ServerWatch()
      _ = watch.look(isInTrouble: true, isStanding: isDragged, wantsPlay: !isDragged, now: 0)
      XCTAssertTrue(watch.look(isInTrouble: true, isStanding: isDragged, wantsPlay: !isDragged, now: 4))
      XCTAssertFalse(watch.look(isInTrouble: true, isStanding: false, wantsPlay: false, now: 5))
      XCTAssertEqual(watch.hears(.gone, now: 5), .nothing)
      XCTAssertTrue(watch.look(isInTrouble: true, isStanding: false, wantsPlay: true, now: 13))
      XCTAssertEqual(watch.hears(.gone, now: 13), .tell)
    }
  }

  /// For `TrustWatch`: only then it is the way of asking.
  func testAServerIsThereWhereItWasNeverAway() {
    var watch = ServerWatch()
    _ = watch.look(isInTrouble: true, isStanding: true, wantsPlay: true, now: 0)
    _ = watch.hears(.there, now: 1)
    XCTAssertTrue(watch.isThere)
    _ = watch.look(isInTrouble: false, isStanding: true, wantsPlay: true, now: 2)
    XCTAssertFalse(watch.isThere)
    _ = watch.look(isInTrouble: true, isStanding: true, wantsPlay: true, now: 3)
    _ = watch.hears(.away, now: 4)
    _ = watch.hears(.there, now: 6)
    XCTAssertFalse(watch.isThere)
  }

  func testWhatTheServerSays() {
    XCTAssertEqual(ServerWatch.Answer(nil, after: 0.1), .there)
    for status in [404, 410] { XCTAssertEqual(ServerWatch.Answer(FailureMapper.http(status), after: 6), .gone) }
    XCTAssertEqual(ServerWatch.Answer(FailureMapper.pageInstead, after: 0.1), .page)
    for status in [401, 403, 429, 503] {
      XCTAssertEqual(ServerWatch.Answer(FailureMapper.http(status), after: 0.1), .other)
    }
    XCTAssertEqual(ServerWatch.Answer(FailureMapper.lostConnection, after: 0.1), .away)
    XCTAssertEqual(ServerWatch.Answer(FailureMapper.lostConnection, after: 8), .silent)
  }
}
