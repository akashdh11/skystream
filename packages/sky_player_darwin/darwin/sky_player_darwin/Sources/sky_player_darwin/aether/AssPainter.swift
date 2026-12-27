import CoreText
import Foundation
import SkyMpv
import SkyPlayerCore

/// Draws the lines of a styled subtitle with libass, for one track of one film.
///
/// It works on a queue of its own: a sign with many layers can take longer than a picture of the film shows. What it is
/// given there comes in the order of the calls.
final class AssPainter: @unchecked Sendable {
  struct Piece: @unchecked Sendable {
    let image: CGImage
    /// In points, with y going down.
    let place: CGRect
  }

  enum Painted {
    /// As the last time.
    case same
    case other([Piece])
  }

  /// For a style whose font neither the film nor the system has.
  private static let family = "Arial"
  /// For Chinese and Japanese signs that the style's font lacks. The system would take PingFang, whose outlines
  /// libass can't read.
  static let signsFamily = {
    #if os(macOS)
      "Hiragino Sans GB"
    #else
      "Hiragino Sans"
    #endif
  }()
  private static let signs = CTFontCreateWithName(signsFamily as CFString, 0, nil)
  /// In megabytes, for the letters it has drawn. libass itself would take 128.
  private static let cache: Int32 = 32

  /// Whether it would write a part of `text` as empty boxes, where the film brings no fonts.
  static func lacks(_ text: String) -> Bool {
    text.unicodeScalars.contains { sign in
      guard sign.properties.isIdeographic else { return sign.properties.isEmojiPresentation }
      let units = Array(String(sign).utf16)
      var glyphs = Array(repeating: CGGlyph(0), count: units.count)
      return !CTFontGetGlyphsForCharacters(signs, units, &glyphs, units.count)
    }
  }

  private let queue = DispatchQueue(label: "dev.akash.skyplayer.styled", qos: .userInitiated)
  // All of these are the queue's own.
  private var library: OpaquePointer?
  private var renderer: OpaquePointer?
  private var track: UnsafeMutablePointer<ASS_Track>?
  private var pixels: SubtitleFrame.Pixels?

  /// `head`: the file as far as its first line, with the styles.
  init(head: String, fonts: [String: Data]) {
    queue.async { [self] in
      library = ass_library_init()
      guard let library else { return }
      // By itself it writes to the app's log.
      ass_set_message_cb(library, { _, _, _, _ in }, nil)
      renderer = ass_renderer_init(library)
      track = ass_new_track(library)
      guard let renderer, let track else { return }
      ass_set_hinting(renderer, ASS_HINTING_NONE)
      ass_set_cache_limits(renderer, 0, Self.cache)
      // `AssFeed` knows better what has been there.
      ass_set_check_readorder(track, 0)
      var head = head.replacingOccurrences(of: "\0", with: "")
      head.withUTF8 { ass_process_codec_private(track, chars($0), Int32($0.count)) }
      take(fonts)
    }
  }

  deinit {
    if let track { ass_free_track(track) }
    if let renderer { ass_renderer_done(renderer) }
    if let library { ass_library_done(library) }
  }

  /// The film's own, which come some seconds behind its first picture.
  func add(_ fonts: [String: Data]) { queue.async { [self] in take(fonts) } }

  func add(_ lines: [AssFeed.Line]) {
    queue.async { [self] in
      guard let track else { return }
      for line in lines {
        var event = line.event
        event.withUTF8 { ass_process_chunk(track, chars($0), Int32($0.count), line.startMs, line.lengthMs) }
      }
    }
  }

  /// It has no lines any more.
  func forget() { queue.async { [self] in if let track { ass_flush_events(track) } } }

  /// The film stands at `ms`. `anyway`: also where it looks as the last time.
  func paint(
    at ms: Int64, on pixels: SubtitleFrame.Pixels, anyway: Bool, then show: @escaping @MainActor (Painted) -> Void
  ) {
    queue.async { [self] in
      let painted = paint(at: ms, on: pixels, anyway)
      DispatchQueue.main.async { MainActor.assumeIsolated { show(painted) } }
    }
  }

  // MARK: - on the queue

  private func take(_ fonts: [String: Data]) {
    guard let library, let renderer else { return }
    for (name, data) in fonts {
      data.withUnsafeBytes { ass_add_font(library, name, chars($0.bindMemory(to: UInt8.self)), Int32($0.count)) }
    }
    // It looks for fonts only here.
    let signs = CTFontCopyAttribute(Self.signs, kCTFontURLAttribute) as? URL
    ass_set_fonts(renderer, signs?.path, Self.family, Int32(ASS_FONTPROVIDER_AUTODETECT.rawValue), nil, 0)
  }

  private func paint(at ms: Int64, on pixels: SubtitleFrame.Pixels, _ anyway: Bool) -> Painted {
    guard let renderer, let track else { return .other([]) }
    // libass doesn't know how many of its pixels go into a point.
    let anyway = anyway || pixels != self.pixels
    if pixels != self.pixels {
      self.pixels = pixels
      ass_set_frame_size(renderer, Int32(pixels.width), Int32(pixels.height))
      ass_set_storage_size(renderer, Int32(pixels.codedWidth), Int32(pixels.codedHeight))
      ass_set_margins(renderer, Int32(pixels.top), Int32(pixels.bottom), Int32(pixels.left), Int32(pixels.right))
      ass_set_use_margins(renderer, pixels.usesMargins ? 1 : 0)
      ass_set_line_position(renderer, pixels.linePosition)
    }
    var change: Int32 = 0
    let first = ass_render_frame(renderer, track, ms, &change)
    guard anyway || change != 0 else { return .same }
    let toView = CGAffineTransform(scaleX: 1 / pixels.scale, y: 1 / pixels.scale)
      .translatedBy(x: Double(pixels.x), y: Double(pixels.y))
    let stencils = sequence(first: first, next: { $0?.pointee.next }).prefix { $0 != nil }.compactMap(Stencils.One.init)
    return .other(
      Stencils.pieces(stencils.map(\.area)).compactMap { piece in
        Self.image(piece.members.map { stencils[$0] }, piece.area).map {
          Piece(
            image: $0, place: piece.area.rect.applying(toView))
        }
      })
  }

  private static func image(_ stencils: [Stencils.One], _ area: Stencils.Area) -> CGImage? {
    let count = area.width * area.height
    let pixels = UnsafeMutableBufferPointer<UInt32>.allocate(capacity: count)
    pixels.initialize(repeating: 0)
    Stencils.blend(stencils, into: pixels, of: area)
    let data = Data(
      bytesNoCopy: pixels.baseAddress!, count: count * 4, deallocator: .custom { it, _ in it.deallocate() })
    return CGDataProvider(data: data as CFData).flatMap {
      CGImage(
        width: area.width, height: area.height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: area.width * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: [.byteOrder32Little, CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue)],
        provider: $0, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
  }

  private func chars(_ bytes: UnsafeBufferPointer<UInt8>) -> UnsafePointer<CChar>? {
    UnsafeRawPointer(bytes.baseAddress)?.assumingMemoryBound(to: CChar.self)
  }
}

extension Stencils.One {
  fileprivate init?(_ image: UnsafeMutablePointer<ASS_Image>?) {
    guard let image = image?.pointee, let bitmap = image.bitmap else { return nil }
    self.init(
      bitmap: bitmap, stride: Int(image.stride),
      area: Stencils.Area(x: Int(image.dst_x), y: Int(image.dst_y), width: Int(image.w), height: Int(image.h)),
      colour: image.color)
  }
}
