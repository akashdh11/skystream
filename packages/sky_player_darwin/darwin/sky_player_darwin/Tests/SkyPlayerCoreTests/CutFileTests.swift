import XCTest

@testable import SkyPlayerCore

final class CutFileTests: XCTestCase {
  private var file = CutFile()

  func testItReadsTheTwoLines() {
    XCTAssertEqual(CutFile.Line("[HLSSegmentProducer] init OK (baseIndex=4, segments=2, targetDur=0.500s)"), .begins)
    let end = "[HLSSegmentProducer] pump finished: reason="
    XCTAssertEqual(CutFile.Line(end + "eof packetsRead=0 packetsWritten=0 lastError=0"), .findsNothing)
    // It read the rest of the film: that is how every film ends.
    XCTAssertNil(CutFile.Line(end + "eof packetsRead=0815 packetsWritten=815"))
    XCTAssertNil(CutFile.Line(end + "eof packetsRead=7143 packetsWritten=2401 lastError=0"))
    // The server is away, or somebody has stopped it.
    XCTAssertNil(CutFile.Line(end + "readError packetsRead=0 packetsWritten=0 lastError=-5"))
    XCTAssertNil(CutFile.Line(end + "stopRequested packetsRead=0 packetsWritten=0"))
    XCTAssertNil(CutFile.Line("[HLSVideoEngine] seg4: cache miss after 24014ms (cache=1 restarted=true)"))
  }

  func testAFileThatHasNoMoreIsOverOnceThePlayerHasRunDry() {
    file.hear(.begins)
    file.hear(.findsNothing)
    // The reader is ahead of the picture.
    for now in stride(from: 0.0, to: 5, by: 0.25) { XCTAssertFalse(file.look(isWaiting: false, now: now)) }
    XCTAssertFalse(file.look(isWaiting: true, now: 5))
    XCTAssertFalse(file.look(isWaiting: true, now: 6.75))
    XCTAssertTrue(file.look(isWaiting: true, now: 7))
  }

  func testAServerThatIsSlowIsNoCutFile() {
    file.hear(.begins)
    for now in stride(from: 0.0, to: 120, by: 0.25) { XCTAssertFalse(file.look(isWaiting: true, now: now)) }
  }

  func testAReaderThatStartsAgainMayFindSomething() {
    file.hear(.findsNothing)
    XCTAssertFalse(file.look(isWaiting: true, now: 0))
    file.hear(.begins)
    XCTAssertFalse(file.look(isWaiting: true, now: 10))
  }

  func testASeekBackPlaysWhatIsThere() {
    file.hear(.findsNothing)
    XCTAssertFalse(file.look(isWaiting: true, now: 0))
    file.seekBegins()
    XCTAssertFalse(file.look(isWaiting: true, now: 10))
  }

  /// A word about the place before comes late, and the seek lands at once.
  func testOnlyALongWaitCounts() {
    file.hear(.findsNothing)
    XCTAssertFalse(file.look(isWaiting: true, now: 0))
    XCTAssertFalse(file.look(isWaiting: false, now: 1))
    XCTAssertFalse(file.look(isWaiting: true, now: 2.5))
  }

  func testItIsJudgedByWhereTheFilmLastMoved() {
    // Into the last tenth, which would count as the end of a whole film.
    XCTAssertEqual(CutFile.place(wanted: 6900, lastMoved: 2400, length: 7200), 2400)
    XCTAssertEqual(CutFile.place(wanted: 6900, lastMoved: nil, length: 7200), 0)
    XCTAssertEqual(CutFile.place(wanted: 36, lastMoved: 35.8, length: 60), 35.8)
  }

  /// Many a whole file has nothing in its last seconds, and who drags there wants the end.
  func testAtTheVeryEndItIsTheEnd() {
    XCTAssertEqual(CutFile.place(wanted: 7196, lastMoved: 2400, length: 7200), 7196)
  }

  func testItTellsWhatItKnows() {
    XCTAssertFalse(file.hasFoundNothing)
    file.hear(.findsNothing)
    XCTAssertTrue(file.hasFoundNothing)
    file.seekBegins()
    XCTAssertFalse(file.hasFoundNothing)
  }
}
