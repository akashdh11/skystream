import CoreGraphics

/// Where the subtitles stand that are drawn here: on the picture, whatever its fit, but never outside the view. All of
/// it is in points, with y going down. A zoom is for the picture alone.
public struct SubtitleFrame: Equatable, Sendable {
  public let view: CGSize
  /// The film's picture in the view. With `crop` it is the larger of the two.
  public let picture: CGRect
  /// The size of the picture as it is coded, whose pixels needn't be square.
  public let coded: CGSize
  /// The part of the view, from left to right, that nothing covers.
  private let room: Side

  private struct Side: Equatable {
    var from, to: Double
    var width: Double { to - from }
    var middle: Double { (from + to) / 2 }
    func holds(_ rect: CGRect) -> Bool { rect.minX >= from - 0.5 && rect.maxX <= to + 0.5 }
  }

  /// `shown`: the picture's size with the shape of its pixels worked in. `left` and `right`: the parts of the view's
  /// width that something covers. Nil: there is nothing to draw on.
  public init?(
    view: CGSize, shown: CGSize, coded: CGSize, fit: SkyVideoFit, left: Double = 0, right: Double = 0
  ) {
    guard view.width >= 1, view.height >= 1, shown.width >= 1, shown.height >= 1 else { return nil }
    self.view = view
    self.coded = coded.width >= 1 && coded.height >= 1 ? coded : shown
    // More than that, and there is no room for a line at all.
    let isCovered = left >= 0 && right >= 0 && left + right <= 0.9
    room = isCovered ? Side(from: left * view.width, to: (1 - right) * view.width) : Side(from: 0, to: view.width)
    let scales = (x: view.width / shown.width, y: view.height / shown.height)
    let size =
      switch fit {
      case .fit, .original: CGSize(shown, times: min(scales.x, scales.y))
      case .crop: CGSize(shown, times: max(scales.x, scales.y))
      case .stretch: view
      }
    picture = CGRect(
      x: (view.width - size.width) / 2, y: (view.height - size.height) / 2, width: size.width, height: size.height)
  }

  // MARK: - pictures

  /// The place of each picture of a subtitle. Its `position` is in fractions of its canvas, which `.zero` says is the
  /// film's own.
  ///
  /// The canvas lies on the coded frame first, as wide as that and around its middle: a film that lost its black bars
  /// keeps the canvas of the disc. Only then does it take on the shape in which the film is shown.
  ///
  /// Where something covers a side of it, it is laid into the room that is left, smaller if it must be.
  public func places(_ images: [(position: CGRect, canvas: CGSize)]) -> [CGRect] {
    let places = images.map { place($0.position, on: $0.canvas) }
    // What a crop cuts off comes back into the view, all of a side by as much, so that no line lands on another.
    let below = places.filter { hasRoom($0) && $0.midY > view.height / 2 }.map { $0.maxY - view.height }.max() ?? 0
    let above = places.filter { hasRoom($0) && $0.midY < view.height / 2 }.map { -$0.minY }.max() ?? 0
    return places.map { place in
      guard hasRoom(place) else { return place }
      let x = min(max(place.minX, 0), view.width - place.width)
      let y = place.midY > view.height / 2 ? -max(below, 0) : place.midY < view.height / 2 ? max(above, 0) : 0
      return CGRect(x: x, y: place.minY + y, width: place.width, height: place.height)
    }
  }

  private func place(_ position: CGRect, on canvas: CGSize) -> CGRect {
    let canvas = canvas.width >= 1 && canvas.height >= 1 ? canvas : coded
    let height = canvas.height * coded.width / canvas.width * picture.height / coded.height
    let plane = CGRect(x: picture.minX, y: picture.midY - height / 2, width: picture.width, height: height)
    let isFree = coversNothing || room.holds(plane)
    let scale = isFree ? 1 : min(1, room.width / plane.width)
    let left = isFree ? plane.minX : room.middle - plane.width * scale / 2
    let size = CGSize(width: position.width * plane.width * scale, height: position.height * height * scale)
    // Up and down each keeps to the edge that it belongs to.
    let top =
      switch position.midY {
      case (2 / 3)...: plane.maxY - (1 - position.maxY) * height * scale - size.height
      case ..<(1 / 3): plane.minY + position.minY * height * scale
      default: plane.minY + position.midY * height - size.height / 2
      }
    return CGRect(x: left + position.minX * plane.width * scale, y: top, width: size.width, height: size.height)
  }

  private var coversNothing: Bool { room == Side(from: 0, to: view.width) }

  /// A picture for the whole screen stays with the film's.
  private func hasRoom(_ place: CGRect) -> Bool {
    place.width <= view.width && place.height <= view.height / 2
  }

  // MARK: - text in the file's own style

  /// What libass wants to know, in pixels.
  ///
  /// Lines without a place of their own are laid out in the frame, and what the file puts somewhere stays there on the
  /// picture, also where that is outside the frame.
  public struct Pixels: Equatable, Sendable {
    /// How many there are to a point.
    public let scale: Double
    /// The frame in the view: all of it, or the part beside what covers a side.
    public let x, y, width, height: Int
    /// From each edge of the frame to the picture's. Below 0 where the picture goes on outside.
    public let top, bottom, left, right: Int
    /// Whether lines keep to the frame rather than to the picture. Into black bars they don't go.
    public let usesMargins: Bool
    public let codedWidth, codedHeight: Int
    /// How far lines without a place of their own rise, in percent.
    public let linePosition: Double
  }

  /// More pixels than this, along the longer side, take longer to draw than anybody sees.
  private static let mostPixels = 2560.0

  /// `lift`: the part of the view, from below, that the controls take.
  public func pixels(scale: Double, lift: Double) -> Pixels {
    let scale = min(scale, Self.mostPixels / max(view.width, view.height))
    func round(_ points: Double) -> Int { Int((points * scale).rounded()) }
    let visible = picture.intersection(CGRect(origin: .zero, size: view))
    // Most of the way may be a black bar.
    let rise = visible.maxY - view.height * (1 - (lift.isFinite ? min(max(lift, 0), 1) : 0))
    let isFree = coversNothing || room.holds(picture)
    let frame =
      isFree
      ? CGRect(origin: .zero, size: view)
      : CGRect(x: room.from, y: visible.minY, width: room.width, height: visible.height)
    let margins = (
      top: round(picture.minY - frame.minY), bottom: round(frame.maxY - picture.maxY),
      left: round(picture.minX - frame.minX), right: round(frame.maxX - picture.maxX)
    )
    return Pixels(
      scale: scale, x: round(frame.minX), y: round(frame.minY), width: round(frame.width), height: round(frame.height),
      top: margins.top, bottom: margins.bottom, left: margins.left, right: margins.right,
      usesMargins: !isFree || min(margins.top, margins.bottom, margins.left, margins.right) < 0,
      codedWidth: Int(coded.width), codedHeight: Int(coded.height),
      linePosition: min(max(rise / visible.height, 0), 1) * 100)
  }
}

extension CGSize {
  fileprivate init(_ size: CGSize, times scale: Double) {
    self.init(width: size.width * scale, height: size.height * scale)
  }
}
