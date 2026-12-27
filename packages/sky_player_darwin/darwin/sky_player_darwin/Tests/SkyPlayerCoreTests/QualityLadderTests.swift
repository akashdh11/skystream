import XCTest

@testable import SkyPlayerCore

final class QualityLadderTests: XCTestCase {
  private typealias Variant = QualityLadder.Variant

  private func variant(_ height: Int?, _ peak: Int?, _ frames: Double? = nil, hdr: String? = nil) -> Variant {
    Variant(height: height, peakBitrate: peak, frameRate: frames, hdr: hdr)
  }

  /// `v:6000000 1080p` for each track.
  private func lines(_ variants: [Variant]) -> [String] {
    QualityLadder(variants).tracks.map { "\($0.id) \($0.label)" }
  }

  func testATrackIsTheVariantAsItWasDeclared() {
    let variant = Variant(
      width: 1920, height: 1080, peakBitrate: 6_000_000, frameRate: 23.976, codec: "hvc1.2.4.L123", hdr: "hdr10")
    XCTAssertEqual(
      QualityLadder([variant]).tracks,
      [
        SkyTrack(
          type: .video, id: "v:6000000", label: "1080p", codec: "hvc1.2.4.L123", width: 1920, height: 1080,
          frameRate: 23.976, bitrate: 6_000_000, hdr: "hdr10")
      ])
  }

  func testTheTracksAreTheHeightsHighestFirst() {
    XCTAssertEqual(
      lines([variant(360, 800_000), variant(2160, 16_000_000), variant(720, 3_000_000), variant(1080, 6_000_000)]),
      ["v:16000000 2160p", "v:6000000 1080p", "v:3000000 720p", "v:800000 360p"])
  }

  /// A limit lets AVPlayer take any variant below it, so it can't tell two of one height apart.
  func testAHeightIsOneTrackAndStandsForItsBestVariant() {
    XCTAssertEqual(
      lines([variant(1080, 4_000_000), variant(1080, 8_000_000), variant(1080, 6_000_000), variant(720, 2_000_000)]),
      ["v:8000000 1080p", "v:2000000 720p"])
  }

  func testFastPicturesAreATrackOfTheirOwn() {
    let rates: [(Double?, String)] = [
      (nil, "1080p"), (0, "1080p"), (23.976, "1080p"), (25, "1080p"), (29.97, "1080p"), (30, "1080p"),
      (30.02, "1080p"), (48, "1080p48"), (50, "1080p50"), (59.94, "1080p60"), (60, "1080p60"), (.nan, "1080p"),
      (.infinity, "1080p"), (-1, "1080p"),
    ]
    for (rate, label) in rates {
      XCTAssertEqual(lines([variant(1080, 6_000_000, rate)]), ["v:6000000 \(label)"], "\(rate ?? 0) frames")
    }
    XCTAssertEqual(
      lines([variant(1080, 6_000_000, 25), variant(720, 5_000_000, 50), variant(1080, 9_000_000, 50)]),
      ["v:9000000 1080p50", "v:6000000 1080p", "v:5000000 720p50"])
  }

  func testHdrIsClaimedOnlyWhereEveryVariantOfTheTrackHasIt() {
    let hdr = { (variants: [Variant]) in QualityLadder(variants).tracks.map(\.hdr) }
    XCTAssertEqual(hdr([variant(2160, 9, hdr: "hdr10"), variant(2160, 8, hdr: "hdr10")]), ["hdr10"])
    XCTAssertEqual(hdr([variant(2160, 9, hdr: "hdr10"), variant(2160, 8)]), [nil])
    XCTAssertEqual(hdr([variant(2160, 9, hdr: "dv"), variant(2160, 8, hdr: "hdr10")]), [nil])
    XCTAssertEqual(hdr([variant(2160, 9, hdr: "dv"), variant(1080, 8)]), ["dv", nil], "another track doesn't count")
  }

  func testAVariantWithoutAHeightOrABitrateGivesNoTrack() {
    XCTAssertEqual(lines([]), [])
    XCTAssertEqual(lines([variant(nil, 128_000), variant(0, 128_000), variant(1080, nil), variant(1080, 0)]), [])
    XCTAssertEqual(lines([variant(nil, 128_000), variant(1080, 6_000_000)]), ["v:6000000 1080p"])
  }

  /// One limit is one choice, and ids are told apart by it.
  func testTwoHeightsWithOneBitrateAreOneTrack() {
    XCTAssertEqual(
      lines([variant(720, 5_000_000), variant(1080, 5_000_000), variant(480, 1_000_000)]),
      ["v:5000000 1080p", "v:1000000 480p"])
  }

  func testAPickedTrackLimitsTheBitrateToItsOwn() {
    let ladder = QualityLadder([variant(1080, 4_000_000), variant(1080, 6_000_000), variant(720, 3_000_000)])
    let picks: [(String, Int?)] = [
      ("v:6000000", 6_000_000), ("v:3000000", 3_000_000), ("v:4000000", nil), ("v:1", nil), ("v:", nil), ("", nil),
      (SkyTrack.autoId, nil), (SkyTrack.offId, nil),
    ]
    for (id, limit) in picks { XCTAssertEqual(ladder.cap(forTrack: id), limit, id) }
  }

  func testAutomaticQualityStopsAtTheBestVariantThatIsNotTaller() {
    let ladder = QualityLadder([
      variant(360, 800_000), variant(720, 5_000_000, 50), variant(720, 3_000_000), variant(1080, 4_500_000),
      variant(2160, 16_000_000), variant(nil, 128_000),
    ])
    let limits: [(Int?, Int?)] = [
      (nil, nil), (4320, 16_000_000), (2160, 16_000_000), (1440, 5_000_000), (1080, 5_000_000), (1079, 5_000_000),
      (720, 5_000_000), (719, 800_000), (360, 800_000),
      // All are taller: the lowest one still plays.
      (240, 800_000), (0, 800_000),
    ]
    for (height, limit) in limits { XCTAssertEqual(ladder.cap(maxHeight: height), limit, "\(height ?? -1)") }
  }

  func testWhereAllAreTallerTheLowestOneIsTheSmallestOfItsHeight() {
    let ladder = QualityLadder([variant(1080, 2_000_000), variant(720, 5_000_000), variant(720, 3_000_000)])
    XCTAssertEqual(ladder.cap(maxHeight: 480), 3_000_000)
  }

  func testAMasterWithoutHeightsHasNoLimit() {
    XCTAssertNil(QualityLadder([]).cap(maxHeight: 720))
    XCTAssertNil(QualityLadder([variant(nil, 6_000_000), variant(nil, 800_000)]).cap(maxHeight: 720))
  }

  /// A height would make AVPlayer blind for the size of its view.
  func testAScreenCutsOffWhatIsTooMuchForItByTheBitrate() {
    let ladder = QualityLadder([
      variant(720, 3_000_000), variant(1080, 6_000_000), variant(2160, 16_000_000), variant(4320, 40_000_000),
      variant(nil, 128_000),
    ])
    XCTAssertEqual(ladder.limit(wanted: nil, screen: 1206, view: nil), .init(peak: 6_000_000))
    XCTAssertEqual(ladder.limit(wanted: nil, screen: 1701, view: nil), .init(peak: 16_000_000))
    XCTAssertEqual(ladder.limit(wanted: nil, screen: 5000, view: nil), .init(), "it needs the tallest")
    XCTAssertEqual(ladder.limit(wanted: nil, screen: nil, view: nil), .init())
  }

  func testAScreenThatNeedsTheTallestHasNoLimit() {
    let ladder = QualityLadder([variant(720, 3_000_000), variant(1080, 6_000_000)])
    XCTAssertEqual(ladder.limit(wanted: nil, screen: 1206, view: nil), .init())
    XCTAssertEqual(ladder.limit(wanted: nil, screen: 1701, view: nil), .init())
  }

  func testATallerPictureWithALowerBitrateIsCutOffByItsHeight() {
    let ladder = QualityLadder([variant(1080, 6_000_000), variant(2160, 5_000_000)])
    XCTAssertEqual(ladder.limit(wanted: nil, screen: 1206, view: nil), .init(height: 1080, peak: 6_000_000))
  }

  func testWhatIsWantedCountsBesideTheScreen() {
    let ladder = QualityLadder([variant(720, 3_000_000), variant(1080, 6_000_000), variant(2160, 16_000_000)])
    XCTAssertEqual(ladder.limit(wanted: 720, screen: 1206, view: nil), .init(height: 720, peak: 3_000_000))
    XCTAssertEqual(ladder.limit(wanted: 1080, screen: 1206, view: nil), .init(height: 1080, peak: 6_000_000))
    XCTAssertEqual(ladder.limit(wanted: 2160, screen: 1206, view: nil), .init(peak: 6_000_000), "the screen needs less")
    XCTAssertEqual(ladder.limit(wanted: 1080, screen: nil, view: nil), .init(height: 1080, peak: 6_000_000))
  }

  /// By itself AVPlayer stays at 1080p there.
  func testAViewThat1080pDoesNotCoverIsToldItsHeight() {
    let ladder = QualityLadder([variant(720, 3_000_000), variant(1080, 6_000_000), variant(2160, 16_000_000)])
    for view in [1361, 1548, 1701, 5000] {
      XCTAssertEqual(
        ladder.limit(wanted: nil, screen: 1701, view: view), .init(height: 2160, peak: 16_000_000), "\(view)")
    }
    for view in [675, 1206, 1350] {
      XCTAssertEqual(ladder.limit(wanted: nil, screen: 1701, view: view), .init(), "\(view)")
    }
    XCTAssertEqual(ladder.limit(wanted: 1080, screen: 1701, view: 1701), .init(height: 1080, peak: 6_000_000))
    XCTAssertEqual(ladder.limit(wanted: nil, screen: 1206, view: 1701), .init(height: 1080, peak: 6_000_000), "off it")
    let three = QualityLadder([variant(1080, 6_000_000), variant(1440, 9_000_000), variant(2160, 16_000_000)])
    XCTAssertEqual(three.limit(wanted: nil, screen: 2160, view: 1548), .init(height: 1440, peak: 9_000_000))
    XCTAssertEqual(QualityLadder([]).limit(wanted: nil, screen: 1701, view: 1701), .init())
  }

  func testBeforeTheQualitiesAreKnownItIsAHeight() {
    let ladder = QualityLadder([])
    XCTAssertEqual(ladder.limit(wanted: nil, screen: 1206, view: nil), .init(height: 1080))
    XCTAssertEqual(ladder.limit(wanted: nil, screen: 1701, view: nil), .init())
    XCTAssertEqual(ladder.limit(wanted: 720, screen: 1701, view: nil), .init(height: 720))
  }

  func testQualitiesThatDoNotTellTheirSizeHaveNoLimitFromTheScreen() {
    let ladder = QualityLadder([variant(nil, 128_000), variant(nil, 6_000_000)])
    XCTAssertEqual(ladder.limit(wanted: nil, screen: 1206, view: 1206), .init())
    XCTAssertEqual(ladder.limit(wanted: 720, screen: 1206, view: 1206), .init(height: 720))
  }

  func testTheTrackThatPlaysIsTheOneItsVariantBelongsTo() {
    let ladder = QualityLadder([
      variant(1080, 8_000_000), variant(1080, 6_000_000), variant(1080, 9_000_000, 50), variant(720, 3_000_000),
      variant(nil, 128_000),
    ])
    let playing: [(Double, String?)] = [
      (8_000_000, "v:8000000"), (6_000_000, "v:8000000"), (9_000_000, "v:9000000"), (3_000_000, "v:3000000"),
      (128_000, nil), (-1, nil), (5_000_000, nil), (.nan, nil),
    ]
    for (bitrate, track) in playing { XCTAssertEqual(ladder.track(loading: bitrate), track, "\(bitrate)") }
  }

  /// Two heights with one limit are one track.
  func testAVariantBesideATrackOfItsBitrateIsThatTrack() {
    let ladder = QualityLadder([variant(720, 5_000_000), variant(720, 2_000_000), variant(1080, 5_000_000)])
    XCTAssertEqual(ladder.track(loading: 2_000_000), "v:5000000")
    XCTAssertEqual(ladder.tracks.map(\.id), ["v:5000000"])
  }
}
