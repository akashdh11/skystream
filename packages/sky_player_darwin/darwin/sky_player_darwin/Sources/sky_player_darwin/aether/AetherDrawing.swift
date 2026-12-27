import Combine
import QuartzCore
import SkyPlayerCore

// The core's tests have this file too, and there `DrawingRig` stands in for the engine.
#if canImport(AetherEngine)
  import AetherEngine
#endif

/// Draws the subtitles that the app can't write by itself: pictures, and lines in a file's own style.
///
/// It draws when others show than before, or in another place. Only for a line that moves it draws again and again, and
/// only while the film plays.
@MainActor
final class AetherDrawing {
  /// What the lines of a track are drawn with. Nil: pictures, or nothing.
  struct Style: Equatable {
    let track: Int
    /// The track's file as far as its first line.
    let head: String
    /// Not from the film itself, so the film's fonts aren't for it.
    let isBeside: Bool
  }

  let view = SubtitleLayerView()
  private unowned let backend: AetherBackend
  /// The time in the file that shows now, in seconds.
  private let now: () -> Double?

  private var style: Style?
  private var painter: AssPainter?
  private var feed = AssFeed()
  /// What shows in the film now, and what of that is drawn here. Nil: whatever it is, it is looked at anew.
  private var all: [SkyCue]?
  private var cues: [SkyCue] = []
  private var pictures: [SubtitleImage] = []
  private var moves = false
  private var frame: SubtitleFrame?
  private var inset = 0.0

  private var isPainting = false
  private var isPaintDue = false
  /// The view no longer shows what was painted last.
  private var isStale = true
  /// Raised where all that was painted, or is being painted, counts no more.
  private var number = 0
  private var link: FrameLink?

  /// The film's own, for as long as it is the same film: they are tens of megabytes, so nobody reads them twice.
  private var fonts: (film: URL, all: [String: Data])?
  /// The film that they were last asked for, and how that goes where the engine doesn't read them itself.
  private var askedForFonts: URL?
  private let firstAsking: FontAsking
  private var asking: FontAsking
  private var asks: Task<Void, Never>?
  private let read: ReadFonts
  private var reading: Task<Void, Never>?
  private var sink: AnyCancellable?

  /// A line is drawn again and again.
  var isMoving: Bool { link != nil }

  /// The picture is in a window of its own or on a TV, and its subtitles with it.
  var isElsewhere = false { didSet { if isElsewhere != oldValue { draw() } } }

  typealias ReadFonts = (_ film: URL, _ headers: [String: String]) async -> MatroskaFonts.Found

  init(
    _ backend: AetherBackend, asking: FontAsking = FontAsking(),
    read: @escaping ReadFonts = { await MatroskaFonts.read(from: $0, headers: $1) }, now: @escaping () -> Double?
  ) {
    self.backend = backend
    self.now = now
    (firstAsking, self.asking, self.read) = (asking, asking, read)
    view.onChange = { [weak self] in self?.look() }
    sink = backend.engine.$fontAttachments.sink { [weak self] in
      self?.take(Dictionary($0.map { ($0.filename, $0.data) }, uniquingKeysWith: { $1 }))
    }
  }

  // MARK: - what shows

  /// `film` comes, or none.
  func forget(for film: URL? = nil) {
    use(nil)
    _ = show([], of: [])
    if fonts?.film != film { fonts = nil }
    if askedForFonts != film {
      askedForFonts = nil
      asks?.cancel()
      reading?.cancel()
      (asking, asks, reading) = (firstAsking, nil, nil)
    }
  }

  /// The style of the first track, or that of none.
  func use(_ style: Style?) {
    guard style != self.style else { return }
    self.style = style
    (painter, feed) = (nil, AssFeed())
    (all, cues) = ([], [])
    clear()
    guard let style else { return }
    painter = AssPainter(head: style.head, fonts: style.isBeside ? [:] : fonts?.all ?? [:])
    if !style.isBeside { fetchFonts() }
  }

  /// `cues` show now, out of `lines`. It gives back those that are the app's to write.
  func show(_ cues: [SkyCue], of lines: [SubtitleCue]) -> [SkyCue] {
    if cues != all {
      all = cues
      self.cues = cues.filter(isOurs)
      let ids = Set(self.cues.map(\.id))
      let bodies = Dictionary(lines.filter { ids.contains($0.id) }.map { ($0.id, $0.body) }) { $1 }
      if style != nil { give(self.cues, bodies) } else { pictures = self.cues.compactMap { bodies[$0.id]?.image } }
      draw()
    }
    return cues.filter { !self.cues.contains($0) }
  }

  private func isOurs(_ cue: SkyCue) -> Bool {
    guard let style else { return cue.spans.isEmpty }
    return !style.isBeside && fonts != nil || !cue.spans.contains { AssPainter.lacks($0.text) }
  }

  private func give(_ cues: [SkyCue], _ bodies: [Int: SubtitleCue.Body]) {
    moves = cues.contains { bodies[$0.id]?.line.map(AssText.moves) == true }
    if feed.isFull, cues.count < 2 {
      feed.forget()
      painter?.forget()
    }
    let new = feed.take(cues) { bodies[$0]?.line }
    if !new.isEmpty { painter?.add(new) }
  }

  // MARK: - where and when

  /// The film plays or stands, its picture has got a size, or the view another one.
  func look() {
    let settings = backend.settings
    let coded = CGSize(width: Int(backend.engine.sourceVideoWidth), height: Int(backend.engine.sourceVideoHeight))
    let frame = backend.shownSize.flatMap {
      SubtitleFrame(
        view: view.bounds.size, shown: $0, coded: coded, fit: settings.fit, left: settings.coveredLeft,
        right: settings.coveredRight)
    }
    if frame != self.frame || settings.subtitleInset != inset {
      (self.frame, inset) = (frame, settings.subtitleInset)
      draw()
    }
    run()
  }

  private func draw() {
    guard !cues.isEmpty, !isElsewhere, let frame else { return clear() }
    if style != nil {
      paint()
    } else {
      let places = frame.places(pictures.map { ($0.position, $0.canvasSize) })
      view.show(zip(pictures, places).map { ($0.cgImage, $1) })
    }
    run()
  }

  private func clear() {
    number += 1
    isStale = true
    view.show([])
    if cues.isEmpty { (pictures, moves) = ([], false) }
    run()
  }

  private func paint() {
    guard let painter, let frame, let now = now() else { return }
    guard !isPainting else {
      isPaintDue = true
      return
    }
    isPainting = true
    let mine = number
    let pixels = frame.pixels(scale: view.scale, lift: inset)
    painter.paint(at: Int64(now * 1000), on: pixels, anyway: isStale) { [weak self] painted in
      guard let self else { return }
      isPainting = false
      if mine == number, case .other(let pieces) = painted {
        isStale = false
        view.show(pieces.map { ($0.image, $0.place) })
      }
      guard isPaintDue else { return }
      isPaintDue = false
      if !cues.isEmpty, !isElsewhere { paint() }
    }
  }

  /// A line that moves is drawn as often as a film has pictures.
  private func run() {
    let isSeen = !isElsewhere && view.window != nil
    let runs = moves && !cues.isEmpty && isSeen && backend.isLoaded && backend.phase == .playing
    if !runs {
      link?.stop()
      link = nil
    } else if link == nil {
      link = FrameLink(on: view) { [weak self] in self?.paint() }
    }
  }

  // MARK: - fonts

  /// They come some seconds behind the first picture, and until then the text shows with the system's.
  private func take(_ all: [String: Data]) {
    guard !all.isEmpty, let film = backend.url else { return }
    let isNew = fonts?.film != film
    fonts = (film, all)
    guard isNew, style?.isBeside == false else { return }
    painter?.add(all)
    // Lines that went to the app without them are drawn from now on.
    self.all = nil
    isStale = true
    draw()
  }

  func hasFonts(of film: URL?) -> Bool { fonts != nil && fonts?.film == film }

  /// The film was opened without its fonts, for nobody wanted its subtitles then.
  private func fetchFonts() {
    guard backend.hasSkippedFonts, let film = backend.url, !hasFonts(of: film) else { return }
    let isNew = askedForFonts != film
    askedForFonts = film
    if backend.readsOnce { askForFonts(of: film) } else if isNew { backend.readFonts() }
  }

  /// Now and later, see `FontAsking`. Where the track is given up it stops, and goes on once it is chosen again.
  private func askForFonts(of film: URL) {
    guard asks == nil else { return }
    asks = Task { [weak self] in
      while !Task.isCancelled, let rest = self?.looksForFonts(of: film) {
        try? await Task.sleep(for: .seconds(rest))
      }
      // Else it is another film's by now.
      if !Task.isCancelled { self?.asks = nil }
    }
  }

  /// When to look again. Nil: nobody wants them now, or nobody will get them.
  private func looksForFonts(of film: URL) -> Double? {
    let isWanted = style?.isBeside == false && backend.readsOnce
    guard isWanted || reading != nil, !asking.isOver, !hasFonts(of: film) else { return nil }
    guard backend.isLoaded else { return 0.5 }
    let loaded = backend.engine.bufferedPosition
    let step = asking.look(
      ahead: loaded - backend.engine.currentTime, isAllThere: backend.length > 0 && loaded > backend.length - 1,
      isInTrouble: backend.hasLostItsServer, now: uptime)
    switch step {
    case .wait(let rest): return rest
    case .ask: readFonts(of: film)
    case .letGo:
      reading?.cancel()
      reading = nil
    }
    return 0.5
  }

  private func readFonts(of film: URL) {
    let (read, headers) = (read, backend.headers)
    reading = Task { [weak self] in
      let found = await read(film, headers)
      guard !Task.isCancelled, let self else { return }
      reading = nil
      asking.hears(found, now: uptime)
      if case .fonts(let all) = found { take(all) }
    }
  }

  private var uptime: Double { ProcessInfo.processInfo.systemUptime }
}

extension SubtitleCue.Body {
  fileprivate var image: SubtitleImage? {
    if case .image(let image) = self { image } else { nil }
  }

  fileprivate var line: String? {
    if case .text(let line) = self { line } else { nil }
  }
}

/// Calls again and again, about as often as a film shows a picture.
@MainActor
private final class FrameLink: NSObject {
  private let call: () -> Void
  private var link: CADisplayLink?

  init(on view: NativeView, _ call: @escaping () -> Void) {
    self.call = call
    super.init()
    #if canImport(UIKit)
      link = CADisplayLink(target: self, selector: #selector(tick))
    #else
      link = view.displayLink(target: self, selector: #selector(tick))
    #endif
    link?.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: 30, preferred: 24)
    link?.add(to: .main, forMode: .common)
  }

  /// The system holds on to it until then.
  func stop() { link?.invalidate() }

  @objc private func tick() { call() }
}
