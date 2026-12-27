import XCTest

@testable import SkyPlayerCore

final class LineSpeedTests: XCTestCase {
  func testItIsTheMeanOfTheLastFiveSeconds() {
    var speed = LineSpeed()
    XCTAssertNil(speed.bytesPerSecond)
    speed.saw(0, at: 10)
    XCTAssertNil(speed.bytesPerSecond, "one look tells nothing")
    speed.saw(1000, at: 11)
    XCTAssertNil(speed.bytesPerSecond, "a second may be the server's slow start")
    speed.saw(2000, at: 12)
    XCTAssertEqual(speed.bytesPerSecond, 1000)
    // It came fast, and then nothing more.
    for second in 13...20 { speed.saw(min(Int64(second - 10) * 1000, 5000), at: Double(second)) }
    XCTAssertEqual(speed.bytesPerSecond, 0)
    speed.saw(10_000, at: 21)
    XCTAssertEqual(speed.bytesPerSecond, 1000)
  }

  func testAfterALongWhileItIsTheTimeSinceTheLastLook() {
    var speed = LineSpeed()
    speed.saw(0, at: 0)
    speed.saw(100, at: 1)
    speed.saw(100_100, at: 101)
    XCTAssertEqual(speed.bytesPerSecond, 1000)
  }

  func testAnotherCountBeginsAnew() {
    var speed = LineSpeed()
    speed.saw(5000, at: 0)
    speed.saw(9000, at: 1)
    speed.saw(100, at: 2)
    XCTAssertNil(speed.bytesPerSecond)
    speed.saw(500, at: 4)
    XCTAssertEqual(speed.bytesPerSecond, 200)
  }

  func testTheFilmsRateIsItsSizeOverItsLength() {
    var stats = SkyStats(videoBitrate: 4_000_000, audioBitrate: 200_000)
    stats.compare(network: 350_000, size: 1_000_000_000, length: 1000)
    XCTAssertEqual(stats.extra, ["networkBytesPerSecond": "350000", "filmBitsPerSecond": "8000000"])
  }

  func testWithoutASizeItIsThatOfItsTracks() {
    for (size, length) in [(nil, 1000), (0, 1000), (1000, 0)] as [(Int64?, Double)] {
      var stats = SkyStats(videoBitrate: 4_000_000, audioBitrate: 200_000)
      stats.compare(network: nil, size: size, length: length)
      XCTAssertEqual(stats.extra, ["filmBitsPerSecond": "4200000"])
    }
    var boaster = SkyStats(videoBitrate: .max, audioBitrate: 1)
    boaster.compare(network: nil, size: nil, length: 0)
    XCTAssertEqual(boaster.extra, [:])
    var unknown = SkyStats()
    unknown.compare(network: nil, size: nil, length: 0)
    XCTAssertEqual(unknown.extra, [:])
  }
}
