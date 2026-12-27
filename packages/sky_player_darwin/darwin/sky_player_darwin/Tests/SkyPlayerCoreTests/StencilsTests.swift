import CoreGraphics
import SkyPlayerCore
import XCTest

final class StencilsTests: XCTestCase {
  // MARK: - blending

  /// `colour` as libass has it: red, green, blue, and how clear it is.
  private func blend(_ stencils: [(colour: UInt32, x: Int, y: Int, width: Int, cover: [UInt8])], _ area: Stencils.Area)
    -> [UInt32]
  {
    let bitmaps = stencils.map { stencil in
      let bitmap = UnsafeMutablePointer<UInt8>.allocate(capacity: stencil.cover.count)
      bitmap.initialize(from: stencil.cover, count: stencil.cover.count)
      return bitmap
    }
    defer { for bitmap in bitmaps { bitmap.deallocate() } }
    let all = zip(stencils, bitmaps).map { stencil, bitmap in
      Stencils.One(
        bitmap: bitmap, stride: stencil.width,
        area: Stencils.Area(
          x: stencil.x, y: stencil.y, width: stencil.width, height: stencil.cover.count / stencil.width),
        colour: stencil.colour)
    }
    var pixels = [UInt32](repeating: 0, count: area.width * area.height)
    pixels.withUnsafeMutableBufferPointer { Stencils.blend(all, into: $0, of: area) }
    return pixels
  }

  func testAColourCoversAsMuchAsItsStencilSays() {
    let pixels = blend([(0xFF80_4000, 1, 1, 2, [255, 0])], Stencils.Area(x: 0, y: 0, width: 3, height: 3))
    XCTAssertEqual(pixels, [0, 0, 0, 0, 0xFFFF_8040, 0, 0, 0, 0])
  }

  /// A layer wants each colour as much weaker as its pixel is clearer.
  func testAHalfClearPixelHasHalfTheColour() {
    let area = Stencils.Area(x: 0, y: 0, width: 1, height: 1)
    XCTAssertEqual(blend([(0xFF00_0000, 0, 0, 1, [128])], area), [0x8080_0000])
    // The colour itself may be half clear: libass counts that the other way round.
    XCTAssertEqual(blend([(0xFF00_007F, 0, 0, 1, [255])], area), [0x8080_0000])
    XCTAssertEqual(blend([(0xFF00_00FF, 0, 0, 1, [255])], area), [0])
  }

  func testTheLaterOneLiesOnTop() {
    let area = Stencils.Area(x: 0, y: 0, width: 1, height: 1)
    XCTAssertEqual(blend([(0x0000_0000, 0, 0, 1, [255]), (0xFFFF_FF00, 0, 0, 1, [255])], area), [0xFFFF_FFFF])
    // White at a half over black.
    XCTAssertEqual(blend([(0x0000_0000, 0, 0, 1, [255]), (0xFFFF_FF00, 0, 0, 1, [128])], area), [0xFF80_8080])
  }

  func testAPieceHasAPlaceOfItsOwn() {
    let pixels = blend([(0x00FF_0000, 100, 50, 1, [255])], Stencils.Area(x: 99, y: 50, width: 3, height: 1))
    XCTAssertEqual(pixels, [0, 0xFF00_FF00, 0])
  }

  // MARK: - pieces

  private func pieces(_ areas: Stencils.Area...) -> [[Int]] { Stencils.pieces(areas).map(\.members) }

  private func area(_ x: Int, _ y: Int, _ width: Int, _ height: Int) -> Stencils.Area {
    Stencils.Area(x: x, y: y, width: width, height: height)
  }

  func testLettersOfALineAreOnePiece() {
    XCTAssertEqual(pieces(area(0, 0, 10, 10), area(12, 0, 10, 10), area(24, 0, 10, 10)), [[0, 1, 2]])
  }

  func testASignAtTheTopAndALineAtTheBottomAreTwo() {
    XCTAssertEqual(pieces(area(0, 0, 300, 50), area(0, 900, 300, 50), area(310, 0, 50, 50)), [[0, 2], [1]])
  }

  /// What lies on something else has to stay above it, so they can't be two.
  func testWhatOverlapsIsOnePieceInItsOrder() {
    let found = Stencils.pieces([
      area(0, 0, 10, 10), area(500, 0, 10, 10), area(0, 0, 510, 10), area(100, 5, 10, 10),
    ])
    XCTAssertEqual(found.map(\.members), [[0, 1, 2, 3]])
    XCTAssertEqual(found[0].area, area(0, 0, 510, 15))
  }

  func testPiecesNeverTouch() {
    var numbers = SystemRandomNumberGenerator()
    for _ in 0..<200 {
      let areas = (0..<Int.random(in: 1...30, using: &numbers)).map { _ in
        area(.random(in: 0...900), .random(in: 0...900), .random(in: 1...200), .random(in: 1...200))
      }
      let found = Stencils.pieces(areas)
      XCTAssertEqual(found.flatMap(\.members).sorted(), Array(areas.indices))
      for piece in found {
        XCTAssertEqual(piece.members, piece.members.sorted())
        for other in found where other.members != piece.members {
          XCTAssertTrue(piece.area.rect.intersection(other.area.rect).isEmpty)
        }
      }
    }
  }

  func testAFlurryIsOnePiece() {
    let snow = (0..<100).map { area($0 % 10 * 100, $0 / 10 * 100, 2, 2) }
    XCTAssertEqual(Stencils.pieces(snow).count, 1)
  }

  func testWhatHasNoSizeIsLeftOut() {
    XCTAssertEqual(pieces(area(0, 0, 0, 10), area(5, 5, 10, 10), area(0, 0, 5, 0)), [[1]])
    XCTAssertTrue(Stencils.pieces([]).isEmpty)
  }
}
