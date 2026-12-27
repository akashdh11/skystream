import XCTest

@testable import SkyPlayerCore

final class FontAskingTests: XCTestCase {
  private static let no = MatroskaFonts.Found.refused(after: nil)

  /// Looks twice a second until `to`, and says when it asked. Each question gets `answer` at once.
  private func asked(
    _ asking: inout FontAsking, to: Double, answer: MatroskaFonts.Found = no,
    _ film: (Double) -> (ahead: Double, isAllThere: Bool, isInTrouble: Bool)
  ) -> [Double] {
    var all: [Double] = []
    for now in stride(from: 0, through: to, by: 0.5) {
      let film = film(now)
      let step = asking.look(
        ahead: film.ahead, isAllThere: film.isAllThere, isInTrouble: film.isInTrouble, now: now)
      if step == .ask {
        all.append(now)
        asking.hears(answer, now: now)
      }
    }
    return all
  }

  func testTheFilmsPictureComesFirst() {
    var asking = FontAsking()
    XCTAssertEqual(asked(&asking, to: 5, answer: .none) { ($0 * 4, false, false) }, [2.5])
    // It never has that much, and a short one never will.
    asking = FontAsking()
    XCTAssertEqual(asked(&asking, to: 30, answer: .none) { _ in (3, false, false) }, [8])
    asking = FontAsking()
    XCTAssertEqual(asked(&asking, to: 30, answer: .none) { _ in (3, true, false) }, [0])
  }

  func testARefusalIsAskedAboutAFewTimesAndLessAndLessOften() {
    var asking = FontAsking()
    XCTAssertEqual(asked(&asking, to: 4000) { _ in (60, false, false) }, [0, 20, 80, 260, 860])
  }

  func testAServerSaysWhenToComeBack() {
    var asking = FontAsking()
    XCTAssertEqual(asked(&asking, to: 100, answer: .refused(after: 45)) { (60, $0 > 9, false) }, [0, 45])
  }

  func testAFilmWithoutFontsIsAskedOnce() {
    for answer in [MatroskaFonts.Found.none, .fonts(["a.ttf": Data([1])])] {
      var asking = FontAsking()
      XCTAssertEqual(asked(&asking, to: 2000, answer: answer) { _ in (60, false, false) }, [0])
    }
  }

  func testNobodyAsksAgainWhileTheFilmNeedsItsLine() {
    var asking = FontAsking()
    XCTAssertEqual(
      asked(&asking, to: 80) { ($0 < 40 ? 60 : $0 < 70 ? 4 : 60, false, 15..<31 ~= $0) }, [0, 31],
      "it had lost its server meanwhile, and that was not for us")
    asking = FontAsking()
    XCTAssertEqual(asked(&asking, to: 60) { ($0 < 5 || $0 > 40 ? 60 : 4, false, false) }, [0, 40.5])
  }

  /// A server may take the new line and hang up on the old one, which is the film's.
  func testAFilmThatHasSufferedIsLeftAlone() {
    var asking = FontAsking()
    XCTAssertEqual(asked(&asking, to: 2000) { (60, false, 3..<5 ~= $0) }, [0])
    XCTAssertTrue(asking.isOver)
    // It was there again at once.
    asking = FontAsking()
    XCTAssertEqual(asked(&asking, to: 30) { (60, false, $0 == 3) }, [0, 20])
  }

  func testTheFilmGetsTheLineForItself() {
    for (trouble, isOver) in [(1.0, true), (30, false)] {
      var asking = FontAsking()
      func look(_ now: Double, _ isInTrouble: Bool) -> FontAsking.Step {
        asking.look(ahead: 60, isAllThere: false, isInTrouble: isInTrouble, now: now)
      }
      XCTAssertEqual(look(0, false), .ask)
      XCTAssertEqual(look(trouble - 0.5, false), .wait(0.5))
      XCTAssertEqual(look(trouble, true), .wait(0.5))
      XCTAssertEqual(look(trouble + 0.5, true), .letGo)
      XCTAssertEqual(asking.isOver, isOver, "an outage long behind the question is none of its doing")
      if !isOver {
        XCTAssertEqual(look(trouble + 20, false), .wait(3))
        XCTAssertEqual(look(trouble + 20.5, false), .ask)
      }
    }
  }

  /// Then its own request is over, and a server that takes one at a time has room.
  func testOnceTheFilmIsThereItIsAskedAtOnce() {
    var asking = FontAsking()
    XCTAssertEqual(asked(&asking, to: 250) { (30, $0 >= 33, false) }, [0, 20, 33, 213])
    // Also where it has said no as often as anybody asks.
    asking = FontAsking()
    XCTAssertEqual(asked(&asking, to: 4000) { (60, $0 >= 1500, false) }, [0, 20, 80, 260, 860, 1500])
    XCTAssertTrue(asking.isOver)
  }
}
