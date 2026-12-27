import XCTest

@testable import SkyPlayerCore

final class MatroskaFontsTests: XCTestCase {
  private static let words: [String: [UInt8]] = [
    "EBML": [0x1A, 0x45, 0xDF, 0xA3], "Segment": [0x18, 0x53, 0x80, 0x67], "SeekHead": [0x11, 0x4D, 0x9B, 0x74],
    "Seek": [0x4D, 0xBB], "SeekID": [0x53, 0xAB], "SeekPosition": [0x53, 0xAC], "Info": [0x15, 0x49, 0xA9, 0x66],
    "Attachments": [0x19, 0x41, 0xA4, 0x69], "AttachedFile": [0x61, 0xA7], "FileName": [0x46, 0x6E],
    "FileMimeType": [0x46, 0x60], "FileData": [0x46, 0x5C], "Cluster": [0x1F, 0x43, 0xB6, 0x75], "Void": [0xEC],
  ]

  /// An element with its length in eight bytes, as muxers write the large ones.
  private func element(_ name: String, _ body: Data, isOpen: Bool = false) -> Data {
    var length = Data([0x01])
    for shift in stride(from: 48, through: 0, by: -8) {
      length.append(isOpen ? 0xFF : UInt8(truncatingIfNeeded: body.count >> shift))
    }
    return Data(Self.words[name]!) + length + body
  }

  private func short(_ name: String, _ body: Data) -> Data {
    Data(Self.words[name]!) + [0x80 | UInt8(body.count)] + body
  }

  private func file(_ name: String, _ type: String, _ data: Data) -> Data {
    element(
      "AttachedFile",
      short("FileName", Data(name.utf8)) + short("FileMimeType", Data(type.utf8)) + element("FileData", data))
  }

  private var attachments: Data {
    element(
      "Attachments",
      file("One.ttf", "application/x-truetype-font", Data(repeating: 1, count: 3000))
        + file("cover.jpg", "image/jpeg", Data(repeating: 2, count: 500))
        + file("Two.OTF", "application/octet-stream", Data(repeating: 3, count: 200))
        + file("readme.txt", "application/octet-stream", Data(repeating: 4, count: 20))
        + file("Three", "font/ttf", Data(repeating: 5, count: 10)))
  }

  /// The attachments stand behind `gap` bytes, and the film's list of places says so.
  private func film(gap: Int, isListed: Bool = true, isOpen: Bool = false) -> Data {
    func head(_ place: Int) -> Data {
      let entry =
        short("SeekID", Data(Self.words["Attachments"]!))
        + short("SeekPosition", Data([24, 16, 8, 0].map { UInt8(truncatingIfNeeded: place >> $0) }))
      return element("SeekHead", isListed ? element("Seek", entry) : Data())
    }
    let before = element("Info", Data(count: 40)) + element("Void", Data(count: gap))
    let place = head(0).count + before.count
    return short("EBML", Data(count: 20))
      + element("Segment", head(place) + before + attachments + element("Cluster", Data(count: 5000)), isOpen: isOpen)
  }

  private func read(_ film: Data) async -> (fonts: [String: Data], asked: [Int]) {
    let (found, asked) = await find(in: film)
    guard case .fonts(let fonts) = found else { return ([:], asked) }
    return (fonts, asked)
  }

  /// `isIn`: whether the server answers the question of that number.
  private func find(in film: Data, isIn: (Int) -> Bool = { _ in true }) async -> (MatroskaFonts.Found, asked: [Int]) {
    var asked: [Int] = []
    let found = await MatroskaFonts.read { from, most, isEnough in
      asked.append(from)
      guard isIn(asked.count) else { return nil }
      var data = Data()
      // It comes in pieces, and stops where it is told to.
      for start in stride(from: from, to: min(film.count, from + most), by: 700) {
        data.append(film[start..<min(film.count, from + most, start + 700)])
        if isEnough(data) { break }
      }
      return data
    }
    return (found, asked)
  }

  func testTheFontsComeAndNothingElse() async {
    let (fonts, asked) = await read(film(gap: 200_000))
    XCTAssertEqual(fonts.mapValues(\.count), ["One.ttf": 3000, "Two.OTF": 200, "Three": 10])
    XCTAssertEqual(fonts["Two.OTF"]?.first, 3)
    XCTAssertEqual(asked.count, 2, "one look, and one for the fonts")
    XCTAssertGreaterThan(asked[1], 200_000)
  }

  func testWithoutAListTheyAreFoundWhereTheyStand() async {
    let (fonts, _) = await read(film(gap: 1000, isListed: false))
    XCTAssertEqual(fonts.count, 3)
  }

  /// One that was sent while it was made doesn't say how long it is.
  func testAFilmOfNoKnownLength() async {
    let (fonts, _) = await read(film(gap: 1000, isOpen: true))
    XCTAssertEqual(fonts.count, 3)
  }

  func testAFilmWithoutAnyIsAskedOnce() async {
    let bare = short("EBML", Data(count: 20)) + element("Segment", element("Info", Data(count: 40)))
    let (fonts, asked) = await read(bare)
    XCTAssertEqual(fonts, [:])
    XCTAssertEqual(asked.count, 1)
  }

  /// Only of the first two somebody asks again.
  func testWhoIsNotLetInKnowsNothing() async {
    for number in 1...2 {
      let (found, asked) = await find(in: film(gap: 200_000)) { $0 != number }
      XCTAssertEqual(found, .refused(after: nil))
      XCTAssertEqual(asked.count, number)
    }
    // Many a server says it with a page.
    let (page, _) = await find(in: Data("<html>Too many connections</html>".utf8))
    XCTAssertEqual(page, .refused(after: nil))
    let (bare, _) = await find(
      in: short("EBML", Data(count: 20)) + element("Segment", element("Info", Data(count: 40))))
    XCTAssertEqual(bare, .none)
  }

  func testAFilmThatWasCutOffHasWhatCame() {
    let all = attachments
    XCTAssertEqual(MatroskaFonts.fonts(in: all.prefix(3500)).mapValues(\.count), ["One.ttf": 3000])
  }

  func testAFontThatReachesOutOfItsFileIsMadeUp() {
    let lie = Data(Self.words["FileData"]!) + [0x48, 0x00] + Data(count: 10)
    let file = element(
      "AttachedFile", short("FileName", Data("Big.ttf".utf8)) + short("FileMimeType", Data("font/ttf".utf8)) + lie)
    let all = element("Attachments", file + file) + Data(count: 5000)
    XCTAssertEqual(MatroskaFonts.fonts(in: all), [:])
  }

  func testWhatIsNoMatroskaFileHasNone() async {
    for data in [Data(), Data(count: 5000), Data(repeating: 0xFF, count: 5000), Data("<html></html>".utf8)] {
      let (fonts, _) = await read(data)
      XCTAssertEqual(fonts, [:])
      XCTAssertEqual(MatroskaFonts.fonts(in: data), [:])
    }
  }

  func testAPlaceThatCantBeIsNone() {
    let entry =
      short("SeekID", Data(Self.words["Attachments"]!))
      + short("SeekPosition", Data([0x7F] + [UInt8](repeating: 0xFF, count: 7)))
    let head = short("EBML", Data(count: 20)) + element("Segment", element("SeekHead", element("Seek", entry)))
    XCTAssertNil(MatroskaFonts.place(in: head))
  }

  /// Bytes of any kind come from a server.
  func testNoBytesBringItDown() async {
    var dice = SystemRandomNumberGenerator()
    let whole = film(gap: 300)
    for _ in 0..<300 {
      var data = whole
      for _ in 0..<8 { data[Int.random(in: 0..<data.count, using: &dice)] = .random(in: 0...255, using: &dice) }
      _ = await read(data.prefix(Int.random(in: 0...data.count, using: &dice)))
    }
  }
}
