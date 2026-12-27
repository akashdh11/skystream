import XCTest

@testable import SkyPlayerCore

final class TrackIdsTests: XCTestCase {
  func testEachKindOfTrackHasItsOwnLetter() {
    XCTAssertEqual(TrackIds.video(6_400_000), "v:6400000")
    XCTAssertEqual(TrackIds.audio(2), "a:2")
    XCTAssertEqual(TrackIds.text(100_003), "t:100003")
    XCTAssertEqual(TrackIds.sideCar(0), "x:0")
  }

  func testAnIdGivesItsNumberBackOnlyToTheOneWhoCounted() {
    let table: [(id: String, engine: Int?, sideCar: Int?)] = [
      ("v:6400000", 6_400_000, nil), ("a:2", 2, nil), ("t:100003", 100_003, nil), ("x:0", nil, 0), ("x:31", nil, 31),
      (SkyTrack.autoId, nil, nil), (SkyTrack.offId, nil, nil), ("", nil, nil), ("7", nil, nil), ("a", nil, nil),
      ("a:", nil, nil), ("a:x", nil, nil), ("a:-1", nil, nil), ("a:+1", nil, nil), ("a: 1", nil, nil),
      ("a:1:2", nil, nil), ("s:1", nil, nil), ("aa:1", nil, nil), ("t:99999999999999999999", nil, nil),
    ]
    for row in table {
      XCTAssertEqual(TrackIds.engineId(row.id), row.engine, row.id)
      XCTAssertEqual(TrackIds.sideCarId(row.id), row.sideCar, row.id)
    }
  }
}
