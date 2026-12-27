#if os(macOS)
  import AppKit
  import Combine
  import SkyPlayerCore

  // What `AetherDrawing` needs of AetherEngine, of the backend and of libass. It is a file of the shell and stands here
  // as a link.

  struct FontAttachment {
    let filename: String
    let data: Data
  }

  struct SubtitleImage {
    let cgImage: CGImage
    let position: CGRect
    let canvasSize: CGSize
  }

  struct SubtitleCue {
    enum Body {
      case text(String)
      case image(SubtitleImage)
    }

    let id: Int
    let body: Body
  }

  enum PlaybackPhase { case playing, paused }

  @MainActor
  final class StandInEngine {
    @Published var fontAttachments: [FontAttachment] = []
    let sourceVideoWidth: Int32 = 1920
    let sourceVideoHeight: Int32 = 1080
    var bufferedPosition = 0.0
    let currentTime = 0.0
  }

  @MainActor
  final class AetherBackend {
    let engine = StandInEngine()
    var settings = SkySettings()
    var url: URL?
    var isLoaded = true
    var phase = PlaybackPhase.playing
    var hasSkippedFonts = false
    var readsOnce = false
    var hasLostItsServer = false
    let length = 100.0
    let headers: [String: String] = [:]
    let shownSize: CGSize? = CGSize(width: 1920, height: 1080)
    private(set) var fontReads = 0
    func readFonts() { fontReads += 1 }
  }

  /// Each line is one picture.
  @MainActor
  final class AssPainter {
    struct Piece {
      let image: CGImage
      let place: CGRect
    }

    enum Painted {
      case same
      case other([Piece])
    }

    static private(set) weak var newest: AssPainter?
    private(set) var fonts: [String: Data]
    private(set) var paints = 0
    private var lines: [AssFeed.Line] = []

    init(head: String, fonts: [String: Data]) {
      self.fonts = fonts
      Self.newest = self
    }

    static func lacks(_ text: String) -> Bool { false }
    func add(_ fonts: [String: Data]) { self.fonts.merge(fonts) { $1 } }
    func add(_ lines: [AssFeed.Line]) { self.lines += lines }
    func forget() { lines = [] }

    func paint(at ms: Int64, on pixels: SubtitleFrame.Pixels, anyway: Bool, then show: (Painted) -> Void) {
      paints += 1
      let showing = lines.filter { $0.startMs <= ms && ms < $0.startMs + $0.lengthMs }
      show(.other(showing.map { _ in Piece(image: Self.dot, place: CGRect(x: 0, y: 0, width: 9, height: 9)) }))
    }

    private static let dot = CGContext(
      data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue)!.makeImage()!
  }
#endif
