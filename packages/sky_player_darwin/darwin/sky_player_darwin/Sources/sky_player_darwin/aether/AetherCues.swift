import AetherEngine
import Combine
import Foundation
import SkyPlayerCore

/// Has the player show the lines of both subtitle tracks on time.
///
/// The engine's clock drives it, so nothing of ours runs in a pause. A timer runs only up to a change that is due before
/// the clock speaks again.
@MainActor
final class AetherCues {
  private unowned let backend: AetherBackend
  private(set) lazy var drawing = AetherDrawing(backend) { [weak self] in self?.placeInTheFile }
  private var schedule = CueSchedule()
  private var readers = (first: CueReader(), second: CueReader())
  /// The lines that AVPlayer has said of the stream's own text. It says none a second time.
  private var streams: [SkyCue] = []
  /// What the player shows. After each load, and each opening anew, it shows nothing.
  private var told = CueSchedule.Lines()

  /// What the clock said last while the film moved, and when. Nil until it speaks again after a load, a seek or a stop:
  /// how far the film has come since then nobody can tell.
  private var heard: (time: Double, at: Double)?
  private var timer: DispatchWorkItem?
  private var isReadDue = false
  /// The engine's number of the last picture for which its track was chosen once more, see `looksForItsEnd`.
  private var askedFor: Int?
  private var sinks: Set<AnyCancellable> = []

  init(_ backend: AetherBackend) {
    self.backend = backend
    let engine = backend.engine
    engine.clock.$sourceTime.sink { [weak self] in self?.hear($0) }.store(in: &sinks)
    engine.$subtitleCues.map { _ in }.merge(with: engine.$secondarySubtitleCues.map { _ in })
      .sink { [weak self] in self?.readSoon() }.store(in: &sinks)
  }

  // MARK: - loads and settings

  /// `film` comes, or none.
  func forget(for film: URL? = nil) {
    streams = []
    schedule.replace([])
    schedule.replaceSecond(nil)
    jump()
    drawing.forget(for: film)
    readers = (CueReader(), CueReader())
    told = CueSchedule.Lines()
  }

  /// The film is there, or there again. The player has taken every line away meanwhile.
  func begin() {
    jump()
    readers = (CueReader(), CueReader())
    told = CueSchedule.Lines()
    read()
  }

  func apply(_ settings: SkySettings, insteadOf old: SkySettings) {
    drawing.look()
    if settings.assRendering != old.assRendering { readSoon() }
    let delay = Double(settings.subtitleDelayMs) / 1000
    guard delay != schedule.delay else { return }
    schedule.delay = delay
    // The engine is ten seconds ahead of the picture anyway. For more it reads a film on a server a second time.
    backend.engine.maximumSubtitleAdvanceSeconds = delay < -10 ? -delay : 0
    show()
  }

  // MARK: - time

  /// The film leaves its place: for another one, or for good. No line of it stays on the picture.
  func leaves() {
    jump()
    show()
  }

  /// The backend has looked at how things stand. A film that stands says its place only here.
  func look() {
    drawing.look()
    guard backend.isLoaded, !backend.isSeeking, backend.isAtItsBeginning else { return }
    if backend.phase != .playing { heard = nil }
    defer { looksForItsEnd() }
    guard backend.phase == .paused else { return arm() }
    let clock = backend.engine.clock
    // A film that was opened in a pause may stand at 0:00 for the engine until it plays.
    hear(backend.place == clock.currentTime ? clock.sourceTime : backend.place)
  }

  private func hear(_ time: Double) {
    // Without a route it has just let go of the film, to open it anew, and says 0:00.
    guard backend.isLoaded, !backend.isSeeking, backend.isAtItsBeginning, backend.engine.videoRoute != .none else {
      return
    }
    heard = backend.phase == .playing ? (time, now) : nil
    schedule.look(at: time)
    show()
  }

  private func jump() {
    heard = nil
    schedule.jump()
  }

  private func show() {
    arm()
    let first = drawing.show(schedule.lines.first, of: backend.engine.subtitleCues)
    let lines = CueSchedule.Lines(first: first, second: schedule.lines.spoken.second)
    guard lines != told, backend.isLoaded else { return }
    told = lines
    backend.tell { $0.backend(backend, didShowCues: lines.first, second: lines.second) }
  }

  private func arm() {
    timer?.cancel()
    timer = nil
    guard backend.isLoaded, !backend.isSeeking, backend.phase == .playing, let place,
      let wait = schedule.wait(from: place, at: backend.settings.rate)
    else { return }
    let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.changeIsDue() } }
    timer = work
    DispatchQueue.main.asyncAfter(deadline: .now() + wait, execute: work)
  }

  private func changeIsDue() {
    guard let place, backend.phase == .playing, !backend.isSeeking else { return }
    schedule.look(at: place)
    show()
  }

  /// Where the film is by now, in seconds of the engine's clock.
  private var place: Double? {
    // A clock that is silent for longer stands.
    guard let heard, now - heard.at < 0.75 else { return nil }
    return heard.time + (now - heard.at) * backend.settings.rate
  }

  /// What shows by now. A clock that has gone back a little takes no line away again.
  private var placeInTheFile: Double? {
    guard let shown = schedule.place else { return nil }
    return place.map { max($0 - schedule.delay, shown) } ?? shown
  }

  private var now: Double { ProcessInfo.processInfo.systemUptime }

  // MARK: - the lines

  /// The text of a stream that AVPlayer reads by itself, as far as it is known: each time all of it, in seconds of the
  /// engine's `sourceTime`.
  func take(_ cues: [SkyCue]) {
    streams = cues
    schedule.replace(cues)
    show()
  }

  /// The engine counts the lines of another track from wherever it likes.
  func textIsAnother() {
    readers.first.forget()
    schedule.replace(streams)
    readSoon()
  }

  func secondIsAnother() {
    readers.second.forget()
    readSoon()
  }

  private func readSoon() {
    guard !isReadDue else { return }
    isReadDue = true
    DispatchQueue.main.async { [weak self] in
      MainActor.assumeIsolated {
        self?.isReadDue = false
        self?.read()
      }
    }
  }

  private func read() {
    let engine = backend.engine
    guard backend.isLoaded, engine.videoRoute != .none else { return }
    drawing.use(style)
    if let track = trackOfTheEngine {
      schedule.replace(readers.first.take(engine.subtitleCues, at: Self.place, text(of: track)))
      looksForItsEnd()
    } else {
      schedule.replace(streams)
    }
    if let track = engine.activeSecondarySubtitleTrackIndex {
      schedule.replaceSecond(readers.second.take(engine.secondarySubtitleCues, at: Self.place, text(of: track)))
    } else {
      schedule.replaceSecond(nil)
    }
    show()
  }

  /// The first track, where the engine has its lines. Of a stream that AVPlayer reads it names the text that is on, a
  /// moment after the start, and has not one line of it: there only a file beside the film is its own.
  private var trackOfTheEngine: Int? {
    let engine = backend.engine
    guard let active = engine.activeSubtitleTrackIndex, engine.videoRoute == .remoteBypass else {
      return engine.activeSubtitleTrackIndex
    }
    return engine.subtitleTracks.contains { $0.id == active && $0.isExternal } ? active : nil
  }

  /// At a seek the engine reads the picture that shows once more. On its software route it may then leave the old one
  /// without any length and keep the new one to itself, and the picture would show until the next one comes (7.85).
  /// Chosen once more, the track is read anew.
  private func looksForItsEnd() {
    guard let cut, cut != askedFor else { return }
    later(by: 0.5) { [weak self] in
      guard let self, cut == self.cut, cut != askedFor, let track = backend.engine.activeSubtitleTrackIndex else {
        return
      }
      askedFor = cut
      backend.engine.selectSubtitleTrack(index: track)
    }
  }

  /// The picture that shows and has no length.
  private var cut: Int? {
    guard let place = schedule.place else { return nil }
    let last = backend.engine.subtitleCues.last { $0.startTime <= place }
    guard let last, case .image = last.body, last.endTime <= last.startTime else { return nil }
    return last.id
  }

  private func later(by seconds: Double, _ work: @escaping @MainActor () -> Void) {
    let mine = backend.number
    DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
      MainActor.assumeIsolated { if self?.backend.number == mine { work() } }
    }
  }

  /// That of the first track, where its lines are drawn as the file wants them.
  private var style: AetherDrawing.Style? {
    let engine = backend.engine
    guard backend.settings.assRendering == .fileStyle,
      let track = engine.subtitleTracks.first(where: { $0.id == engine.activeSubtitleTrackIndex }),
      let head = track.isExternal ? engine.sidecarASSHeader : track.assHeader, isStyled(track)
    else { return nil }
    return AetherDrawing.Style(track: track.id, head: head, isBeside: track.isExternal)
  }

  private func isStyled(_ track: TrackInfo?) -> Bool { track?.codec == "ass" || track?.codec == "ssa" }

  /// The engine's number of a track.
  func isStyled(_ track: Int?) -> Bool { isStyled(backend.engine.subtitleTracks.first { $0.id == track }) }

  private static func place(_ cue: SubtitleCue) -> (id: Int, start: Double, end: Double) {
    (cue.id, cue.startTime, cue.endTime)
  }

  /// How the lines of `track` are to be read: in ASS as the file has them, in a live stream's text with its tags.
  private func text(of track: Int) -> (SubtitleCue) -> CueText {
    let isASS = isStyled(track)
    let hasTags = track >= AetherEngine.liveSubtitleRenditionTrackIDBase
    return { cue in
      switch cue.body {
      case .text(let line) where isASS: AssText.event(line)
      case .text(let line) where hasTags: TaggedText.text(line)
      case .text(let line): CueText(spans: [SkyCueSpan(line)], placement: SkyCuePlacement(cue.placement))
      case .richText(let runs): CueText(spans: runs.map(SkyCueSpan.init), placement: SkyCuePlacement(cue.placement))
      // A picture has a time like every line, but nothing to read.
      case .image: CueText()
      }
    }
  }
}

extension SkyCuePlacement {
  fileprivate init(_ placement: SubtitleTextPlacement?) { self.init(numpad: placement?.alignment ?? 2) }
}

extension SkyCueSpan {
  fileprivate init(_ run: SubtitleTextRun) {
    let argb = run.color.map { 0xFF00_0000 | UInt32($0.r) << 16 | UInt32($0.g) << 8 | UInt32($0.b) }
    self.init(run.text, bold: run.isBold, italic: run.isItalic, underline: run.isUnderlined, textArgb: argb)
  }
}
