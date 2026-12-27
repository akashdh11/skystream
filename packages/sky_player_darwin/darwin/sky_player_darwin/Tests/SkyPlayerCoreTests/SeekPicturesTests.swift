import XCTest

@testable import SkyPlayerCore

@MainActor
final class SeekPicturesTests: XCTestCase {
  private static let (patience, restsAfter) = (Duration.milliseconds(60), Duration.milliseconds(120))

  /// An engine whose decoding lasts until the test says what came of it.
  private final class Engine {
    struct Look {
      let seconds: Double
      let done: CheckedContinuation<Data?, Never>
    }
    var looks: [Look] = []
    var rests = 0
  }

  private let engine = Engine()
  private var answers: [String] = []
  private lazy var pictures = SeekPictures(
    patience: Self.patience, restsAfter: Self.restsAfter,
    look: { [engine] seconds, _ in
      await withCheckedContinuation { engine.looks.append(Engine.Look(seconds: seconds, done: $0)) }
    },
    rest: { [engine] in engine.rests += 1 })

  private func ask(_ name: String, at seconds: Double, maxWidth: Int = 320) {
    pictures.ask(at: seconds, maxWidth: maxWidth) { [self] in
      answers.append("\(name): \($0.map { String(decoding: $0, as: UTF8.self) } ?? "none")")
    }
  }

  private func until(_ what: String, _ isSo: () -> Bool) async {
    let end = ContinuousClock.now + .seconds(10)
    while !isSo(), ContinuousClock.now < end { try? await Task.sleep(for: .milliseconds(2)) }
    XCTAssertTrue(isSo(), what)
  }

  private func decoded(_ look: Int, _ picture: String?) {
    engine.looks[look].done.resume(returning: picture.map { Data($0.utf8) })
  }

  func testAPictureComes() async {
    ask("a", at: 10)
    await until("it looks") { engine.looks.count == 1 }
    decoded(0, "ten")
    await until("it comes") { !answers.isEmpty }
    XCTAssertEqual(answers, ["a: ten"])
  }

  /// A slow phone: each question is answered in time, and the one decoding goes on through all of them.
  func testAPictureThatTakesLongerThanAnAnswerComesAllTheSame() async {
    for name in ["a", "b", "c"] {
      ask(name, at: 10)
      await until("\(name) is answered") { answers.last == "\(name): none" }
    }
    XCTAssertEqual(engine.looks.count, 1)
    ask("d", at: 10.4)
    decoded(0, "ten")
    await until("it comes") { answers.count == 4 }
    XCTAssertEqual(answers.last, "d: ten")
    XCTAssertEqual(engine.looks.count, 1)
  }

  func testAPictureThatCameBetweenTwoQuestionsWaitsForTheNext() async {
    ask("a", at: 10)
    await until("it is answered") { answers == ["a: none"] }
    decoded(0, "ten")
    // Its task takes the main thread once more.
    try? await Task.sleep(for: .milliseconds(20))
    ask("b", at: 10)
    XCTAssertEqual(answers, ["a: none", "b: ten"])
    // Only once: a nearer one may be there by now.
    ask("c", at: 10)
    await until("it looks again") { engine.looks.count == 2 }
    decoded(1, "better")
    await until("it comes") { answers.count == 3 }
    XCTAssertEqual(answers.last, "c: better")
  }

  func testNothingFoundIsLookedForAgain() async {
    ask("a", at: 10)
    await until("it looks") { engine.looks.count == 1 }
    decoded(0, nil)
    await until("it is answered") { answers == ["a: none"] }
    ask("b", at: 10)
    await until("it looks again") { engine.looks.count == 2 }
    decoded(1, "ten")
    await until("it comes") { answers == ["a: none", "b: ten"] }
  }

  func testANewPlaceEndsTheOneBefore() async {
    ask("a", at: 10)
    await until("it looks") { engine.looks.count == 1 }
    ask("b", at: 500)
    XCTAssertEqual(answers, ["a: none"])
    await until("it looks there") { engine.looks.count == 2 }
    XCTAssertEqual(engine.looks[1].seconds, 500)
    decoded(0, "ten")
    decoded(1, "five hundred")
    await until("it comes") { answers.count == 2 }
    XCTAssertEqual(answers, ["a: none", "b: five hundred"])
    // Another size is another picture.
    ask("c", at: 500, maxWidth: 640)
    await until("it looks for that size") { engine.looks.count == 3 }
    decoded(2, "large")
    await until("it comes") { answers.last == "c: large" }
  }

  func testTheEndAnswersAndNothingComesBehindIt() async {
    ask("a", at: 10)
    await until("it looks") { engine.looks.count == 1 }
    pictures.end()
    XCTAssertEqual(answers, ["a: none"])
    decoded(0, "ten")
    try? await Task.sleep(for: .milliseconds(20))
    ask("b", at: 10)
    await until("it looks anew") { engine.looks.count == 2 }
    XCTAssertEqual(answers, ["a: none"])
    decoded(1, "ten")
    await until("it comes") { answers == ["a: none", "b: ten"] }
  }

  func testItRestsOnceTheViewerHasLetGo() async {
    for seconds in [10.0, 500, 900] { ask("a", at: seconds) }
    await until("it rests") { engine.rests == 1 }
    XCTAssertEqual(answers.count, 3)
    // What still ran is ended.
    ask("b", at: 900)
    await until("it looks anew") { engine.looks.last?.seconds == 900 && engine.looks.count >= 2 }
    try? await Task.sleep(for: .milliseconds(20))
    XCTAssertEqual(engine.rests, 1)
    pictures.end()
    for look in engine.looks { look.done.resume(returning: nil) }
  }
}
