import CoreGraphics

/// libass draws a line as stencils: for each a colour, and how much of it every pixel gets. Here they become pictures.
public enum Stencils {
  /// In whole pixels, with y going down.
  public struct Area: Equatable, Sendable {
    public let x, y, width, height: Int

    public init(x: Int, y: Int, width: Int, height: Int) {
      (self.x, self.y, self.width, self.height) = (x, y, width, height)
    }

    public var rect: CGRect { CGRect(x: x, y: y, width: width, height: height) }

    fileprivate func isNear(_ other: Area, _ reach: Int) -> Bool {
      x < other.x + other.width + reach && other.x < x + width + reach && y < other.y + other.height + reach
        && other.y < y + height + reach
    }

    fileprivate func joined(with other: Area) -> Area {
      let (left, top) = (min(x, other.x), min(y, other.y))
      return Area(
        x: left, y: top, width: max(x + width, other.x + other.width) - left,
        height: max(y + height, other.y + other.height) - top)
    }
  }

  public struct One {
    let bitmap: UnsafePointer<UInt8>
    /// From one row to the next. The last one may end earlier.
    let stride: Int
    public let area: Area
    /// `0xRRGGBBTT`: 0 in the last two digits hides what is below, 255 lets all of it through.
    let colour: UInt32

    public init(bitmap: UnsafePointer<UInt8>, stride: Int, area: Area, colour: UInt32) {
      (self.bitmap, self.stride, self.area, self.colour) = (bitmap, stride, area, colour)
    }
  }

  public struct Piece: Equatable, Sendable {
    public let area: Area
    /// By their numbers, in the order in which they are drawn.
    public let members: [Int]
  }

  /// This near to each other, letters are of one piece.
  private static let reach = 32
  private static let mostPieces = 12

  /// Cuts a picture up. A sign at the top and a line at the bottom are two small pictures, where one around both would
  /// be nearly as large as the film's, for every step of a line that moves. No piece touches another.
  public static func pieces(_ areas: [Area]) -> [Piece] {
    var pieces: [Piece] = []
    for (index, area) in areas.enumerated() where area.width > 0 && area.height > 0 {
      var piece = Piece(area: area, members: [index])
      // One that has grown may touch the next.
      while let near = pieces.firstIndex(where: { $0.area.isNear(piece.area, reach) }) {
        let other = pieces.remove(at: near)
        piece = Piece(area: piece.area.joined(with: other.area), members: piece.members + other.members)
      }
      pieces.append(piece)
    }
    if pieces.count > mostPieces {
      let area = pieces.dropFirst().reduce(pieces[0].area) { $0.joined(with: $1.area) }
      pieces = [Piece(area: area, members: pieces.flatMap(\.members))]
    }
    return pieces.map { Piece(area: $0.area, members: $0.members.sorted()) }.sorted { $0.members[0] < $1.members[0] }
  }

  /// Draws `stencils` over each other into the clear `pixels` of `area`, which has room for all of them. A pixel is
  /// `0xAARRGGBB`, its colours as much weaker as it is clearer.
  public static func blend(_ stencils: [One], into pixels: UnsafeMutableBufferPointer<UInt32>, of area: Area) {
    for stencil in stencils {
      let solid = 255 - stencil.colour & 0xFF
      let colour = 0xFF00_0000 | stencil.colour >> 8
      // Two of the four colours at a time, each with eight free bits above it.
      let (redBlue, alphaGreen) = (colour & 0x00FF_00FF, colour >> 8 & 0x00FF_00FF)
      for y in 0..<stencil.area.height {
        let from = stencil.bitmap + y * stencil.stride
        let to = (stencil.area.y - area.y + y) * area.width + stencil.area.x - area.x
        for x in 0..<stencil.area.width where from[x] != 0 {
          let share = divided(UInt32(from[x]) * solid)
          let old = pixels[to + x]
          let low = redBlue * share + (old & 0x00FF_00FF) * (255 - share)
          let high = alphaGreen * share + (old >> 8 & 0x00FF_00FF) * (255 - share)
          pixels[to + x] = divided(low) | divided(high) << 8
        }
      }
    }
  }

  /// By 255, rounded, in both halves of `product`.
  @inline(__always)
  private static func divided(_ product: UInt32) -> UInt32 {
    let sum = product + 0x0080_0080
    return (sum + (sum >> 8 & 0x00FF_00FF)) >> 8 & 0x00FF_00FF
  }
}
