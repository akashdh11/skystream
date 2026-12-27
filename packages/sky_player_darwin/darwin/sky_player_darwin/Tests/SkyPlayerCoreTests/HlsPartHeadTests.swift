import XCTest

@testable import SkyPlayerCore

final class HlsPartHeadTests: XCTestCase {
  /// The same stream by its other number, "private": what it is says a word beside it.
  private var privately: Data {
    var head = HlsPartBytes.hevc
    let place = head.range(of: Data([0x24, 0xE1, 0x00]))!.lowerBound
    head[place] = 0x06
    return head
  }

  func testItTellsAPictureFromSoundAlone() {
    let parts: [(name: String, head: Data, hasPicture: Bool)] = [
      ("HEVC", HlsPartBytes.hevc, true), ("MPEG-2", HlsPartBytes.mpeg2, true), ("H.264", HlsPartBytes.h264, true),
      ("HEVC, privately", privately, true), ("behind forty sounds", HlsPartBytes.fortySounds, true),
      ("AAC", HlsPartBytes.sound, false), ("MPEG sound", HlsPartBytes.mp2, false),
      ("AV1 in MP4", HlsPartBytes.av1Header, true), ("AAC in MP4", HlsPartBytes.soundHeader, false),
    ]
    for (name, head, hasPicture) in parts {
      XCTAssertEqual(HlsPartHead.hasPicture(head), hasPicture, name)
      // As it comes: more of the file behind it, cut anywhere.
      XCTAssertEqual(HlsPartHead.hasPicture(head + Data(repeating: 0xFF, count: 100)), hasPicture, "\(name), and more")
    }
  }

  /// AVPlayer wants HEVC in MP4. It plays the sound of such a stream, and says nothing of the picture.
  func testItKnowsAPictureThatAVPlayerNeverShows() {
    let parts: [(name: String, head: Data, picture: HlsPartHead.Picture?)] = [
      ("HEVC", HlsPartBytes.hevc, .hidden), ("HEVC, privately", privately, .hidden),
      ("H.264", HlsPartBytes.h264, .there),
      // A Mac has a decoder for it.
      ("MPEG-2", HlsPartBytes.mpeg2, .there), ("AV1 in MP4", HlsPartBytes.av1Header, .there),
      ("AAC", HlsPartBytes.sound, .missing), ("under a key", HlsPartBytes.locked, nil),
    ]
    for (name, head, picture) in parts { XCTAssertEqual(HlsPartHead.picture(in: head), picture, name) }
  }

  func testWhatItCannotReadItSays() {
    let parts: [(name: String, head: Data)] = [
      ("nothing", Data()), ("under a key", HlsPartBytes.locked), ("a page", Data("<html></html>".utf8)),
      ("AAC without a container", Data([0xFF, 0xF1, 0x50, 0x80]) + Data(repeating: 0, count: 400)),
      ("without its list of streams", HlsPartBytes.mpeg2.prefix(376)),
      ("half a list of streams", HlsPartBytes.fortySounds.prefix(564)),
    ]
    for (name, head) in parts { XCTAssertNil(HlsPartHead.hasPicture(head), name) }
  }

  /// It comes from a stranger's server. No length in it may lead behind its end.
  func testBrokenBytesDoNoHarm() {
    var dice = RandomStoriesTests.Dice(state: 7)
    for head in [HlsPartBytes.hevc, HlsPartBytes.fortySounds, HlsPartBytes.av1Header] {
      for count in stride(from: 0, to: head.count, by: 7) { _ = HlsPartHead.hasPicture(head.prefix(count)) }
      for _ in 0..<2000 {
        var broken = head
        for _ in 0..<4 {
          broken[Int.random(in: 0..<broken.count, using: &dice)] = UInt8.random(in: 0...255, using: &dice)
        }
        _ = HlsPartHead.hasPicture(broken)
      }
    }
  }
}

extension HlsPartHead {
  fileprivate static func hasPicture(_ head: Data) -> Bool? { picture(in: head).map { $0 != .missing } }
}
