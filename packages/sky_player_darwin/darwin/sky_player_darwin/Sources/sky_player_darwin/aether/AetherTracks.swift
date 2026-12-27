import AetherEngine
import Combine
import Foundation
import SkyPlayerCore

/// Which tracks there are, and which of them play. Nobody else tells the player of them.
@MainActor
final class AetherTracks: AetherPart {
  private unowned let backend: AetherBackend
  let cues: AetherCues
  /// Whoever knows the tracks of a stream that AVPlayer reads by itself. It counts on that route alone, and lasts until
  /// the next load.
  weak var source: (any AetherTrackSource)? { didSet { refresh() } }

  private let reader: AetherFileReader
  private let files: SideFiles
  private var wishes = TrackWishes()
  /// The subtitle that was chosen before a file that can't be had.
  private var before = SkyPicks.Pick.auto
  /// What was asked for last, by the wishes. A sound that can't be had would have the film opened anew for ever.
  private var asked: [SkyTrackType: String] = [:]
  /// The viewer's choice of a sound waits until the engine can open the film anew for it.
  private(set) var isSoundDue = false
  private var isRefreshDue = false
  private var outside = (inWindow: false, onTv: false)
  var isOutside: Bool { outside.inWindow || outside.onTv }
  var isOnTv: Bool { outside.onTv }
  /// Whether the engine has been told to draw the subtitles. It holds on to that, also past the film's end.
  private var isDrawnOutside = false
  private var sinks: Set<AnyCancellable> = []

  init(_ backend: AetherBackend) {
    self.backend = backend
    cues = AetherCues(backend)
    reader = AetherFileReader(backend)
    files = SideFiles(store: SubtitleStore(in: DarwinBackends.subtitles("aether")), reader: reader)
    reader.onShow = { [cues] asSecond in if asSecond { cues.secondIsAnother() } else { cues.textIsAnother() } }
    files.onChange = { [weak self] in self?.filesAreOthers(chosen: $0) }
    let engine = backend.engine
    let changes: [AnyPublisher<Void, Never>] = [
      engine.$audioTracks.map { _ in }.eraseToAnyPublisher(),
      engine.$activeAudioTrackIndex.map { _ in }.eraseToAnyPublisher(),
      engine.$subtitleTracks.map { _ in }.eraseToAnyPublisher(),
      engine.$activeSubtitleTrackIndex.map { _ in }.eraseToAnyPublisher(),
    ]
    Publishers.MergeMany(changes).sink { [weak self] in self?.refreshSoon() }.store(in: &sinks)
    engine.$activeSubtitleTrackIndex.combineLatest(engine.$activeSecondarySubtitleTrackIndex)
      .sink { [weak self] in self?.isAnother($0, $1) }.store(in: &sinks)
  }

  // MARK: - loads

  /// The stream of the sound that the viewer chose before, for the engine's `load`. It takes its own pick where the file
  /// has no such sound, and `refresh` looks whether it is the right one.
  private(set) var firstSound: Int32?

  func willLoad(_ load: SkyLoad, _ options: inout LoadOptions) {
    wishes = TrackWishes(picks: load.picks, preferences: load.request.preferences)
    // The same film goes on: what the viewer had before a file that can't be had, they get back then too.
    if !load.hasPlayed { before = .auto }
    drawsNoneOutside()
    files.begin(load)
    asked = [:]
    isSoundDue = false
    source = nil
    firstSound = nil
    if load.request.source.format != .hls, case .track(let sound) = load.picks.audio {
      firstSound = TrackIds.engineId(sound.id).flatMap(Int32.init(exactly:))
    }
    // The lines of an ASS track as the file has them, for its own style as for the app's: so a change between the two
    // opens nothing anew.
    options.preserveASSMarkup = true
    // So that the engine can show them outside the app. Nobody reads them before that. Of several the system draws the
    // first one for sure.
    options.prepareNativeSubtitles = true
    var languages = load.request.preferences.subtitleLanguages
    if case .track(let text) = load.picks.text, let language = text.language { languages.insert(language, at: 0) }
    options.nativeSubtitlePreferredLanguages = languages
    let film = load.request.source.url
    if cues.drawing.hasFonts(of: film) { options.skipsContainerAttachments = true }
    cues.forget(for: film)
  }

  func didLoad(_ probe: SourceProbe?) {
    files.open()
    refresh()
    cues.begin()
  }

  /// The backend has the film opened once more, and with that the engine drops a sound that it hasn't changed to yet.
  func opensAnew() { asked = [:] }

  /// It has it opened from nothing, and the engine knows no file beside it any more.
  func opensAnotherWay() {
    opensAnew()
    drawsNoneOutside()
    files.areForgotten()
  }

  /// The engine has put the subtitles on again that showed before.
  func didReload() {
    asked[.text] = nil
    didLoad(nil)
  }

  func end() {
    source = nil
    drawsNoneOutside()
    files.begin(nil)
    cues.forget()
  }

  func apply(_ settings: SkySettings, insteadOf old: SkySettings) {
    cues.apply(settings, insteadOf: old)
    files.apply(charset: settings.subtitleCharset)
  }

  // MARK: - the list

  private func refreshSoon() {
    guard !isRefreshDue else { return }
    isRefreshDue = true
    // Not `onNextTurn`: that forgets its work at a new load, and `isRefreshDue` would stay.
    DispatchQueue.main.async { [weak self] in
      MainActor.assumeIsolated {
        self?.isRefreshDue = false
        self?.refresh()
      }
    }
  }

  /// Looks at the list again, and chooses again where it asks for that. While the engine opens a film anew it has no
  /// tracks, and nobody hears of that.
  func refresh() {
    guard backend.isLoaded, backend.engine.videoRoute != .none else { return }
    let tracks = list()
    let sound = wishes.sound(in: tracks, engineChose: !isStreamsOwn && !isSoundDue)
    isSoundDue = false
    if let sound { ask(for: .audio, sound) }
    let text = wishes.text(in: withoutTheLost(tracks))
    if text != tracks.first(where: { $0.type == .text && $0.selected })?.id ?? SkyTrack.offId { ask(for: .text, text) }
    chooseSecond(in: tracks)
    // The engine says at once that another subtitle is on.
    let now = list()
    drawOutside(now)
    backend.tell { $0.backend(backend, didListTracks: now) }
  }

  /// What a stream that AVPlayer reads by itself plays from its start on. Nil: what it chooses.
  func first(_ type: SkyTrackType, of own: [SkyTrack]) -> String? {
    let tracks = own + files.tracks
    if type == .audio { return wishes.sound(in: tracks, engineChose: false) }
    let text = wishes.text(in: withoutTheLost(tracks))
    // Beside a file AVPlayer would draw its own.
    return TrackIds.sideCarId(text) == nil ? text : SkyTrack.offId
  }

  private func withoutTheLost(_ tracks: [SkyTrack]) -> [SkyTrack] {
    let lost = isStreamsOwn ? files.lost.union(backend.hls.lost) : files.lost
    return tracks.filter { !lost.contains($0.id) }
  }

  /// The server has none of the stream's text that was on.
  func losesTheText() {
    asked[.text] = nil
    refresh()
  }

  // MARK: - outside the app

  /// The picture is in a window of its own or on a TV, or in neither. The app's lines aren't there.
  func isOutside(inWindow: Bool, onTv: Bool) {
    outside = (inWindow, onTv)
    cues.drawing.isElsewhere = isOutside
    drawOutside(list())
  }

  /// Not a subtitle made of pictures in a window: the engine would read their text, and run minutes ahead of the film
  /// for it. A file beside the film isn't there either, for the engine takes none after the load.
  private func drawOutside(_ tracks: [SkyTrack]) {
    if isStreamsOwn { source?.isOutside(isOutside) }
    keepCodesOut()
    guard backend.isLoaded, backend.engine.videoRoute == .loopback else { return }
    let text = tracks.first { $0.type == .text && $0.selected }
    let isDrawn = outside.onTv || outside.inWindow && text?.isPictures != true
    guard isDrawn != isDrawnOutside else { return }
    isDrawnOutside = isDrawn
    backend.engine.setNativeSubtitleRendering(isDrawn)
  }

  /// The software route writes the lines into the window's picture as it has them, and those of an ASS track it has with
  /// all their codes, for our own drawing. No line is better than that. There is no switch for it but a delay, which
  /// holds for this drawing alone.
  private func keepCodesOut() {
    let engine = backend.engine
    let hasCodes = hasCodes(engine.activeSubtitleTrackIndex, engine.activeSecondarySubtitleTrackIndex)
    engine.setSoftwareSubtitleDelay(hasCodes ? Self.longerThanAnyFilm : 0)
  }

  /// The engine changes to these subtitles. The lines of a new one come right behind its number, and those of the one
  /// before may still be there: so a delay begins at once, and ends on the next turn.
  private func isAnother(_ first: Int?, _ second: Int?) {
    if hasCodes(first, second) {
      backend.engine.setSoftwareSubtitleDelay(Self.longerThanAnyFilm)
    } else if backend.engine.softwareSubtitleDelaySeconds != 0 {
      DispatchQueue.main.async { [weak self] in MainActor.assumeIsolated { self?.keepCodesOut() } }
    }
  }

  /// A second one counts in the window alone: with such a delay the engine keeps the pictures of the first for longer.
  private func hasCodes(_ first: Int?, _ second: Int?) -> Bool {
    cues.isStyled(first) || outside.inWindow && cues.isStyled(second)
  }

  private static let longerThanAnyFilm = 1_000_000.0

  /// Else the next film would show its lines twice, or have those in its pictures read by the engine for nobody.
  private func drawsNoneOutside() {
    guard isDrawnOutside else { return }
    isDrawnOutside = false
    backend.engine.setNativeSubtitleRendering(false)
  }

  private var isStreamsOwn: Bool { backend.engine.videoRoute == .remoteBypass }

  /// In the film's order, the sounds before the texts, and behind them the files beside it.
  private func list() -> [SkyTrack] {
    let files = files.tracks
    var own = isStreamsOwn ? source?.tracks ?? [] : listOfTheFilm()
    if files.contains(where: \.selected) {
      for index in own.indices where own[index].type == .text { own[index].selected = false }
    }
    return own + files
  }

  private func listOfTheFilm() -> [SkyTrack] {
    let engine = backend.engine
    let sounds = engine.audioTracks.enumerated().map {
      SkyTrack(.audio, $1, place: $0 + 1, isPlaying: $1.id == engine.activeAudioTrackIndex)
    }
    let texts = engine.subtitleTracks.filter { !$0.isExternal }.enumerated().map {
      SkyTrack(.text, $1, place: $0 + 1, isPlaying: $1.id == engine.activeSubtitleTrackIndex)
    }
    return sounds + texts
  }

  // MARK: - the choice

  func select(_ type: SkyTrackType, id: String) {
    asked[type] = nil
    guard type != .video else {
      if isStreamsOwn { source?.select(.video, id: id, inAMoment: false) }
      return
    }
    if type == .text {
      files.isChosen(id, asSecond: false)
      backend.hls.isChosen(id)
      if TrackIds.sideCarId(id) != nil { before = wishes.picks.text }
    }
    let tracks = list()
    switch id {
    case SkyTrack.autoId: wishes.picks[type] = .auto
    case SkyTrack.offId: wishes.picks[type] = .off
    default:
      guard let track = tracks.first(where: { $0.type == type && $0.id == id }) else { return }
      wishes.picks[type] = .track(track)
    }
    // Asked to choose again, we do, though the engine chose the first time.
    if type == .audio, let sound = wishes.sound(in: tracks, engineChose: false) { ask(for: .audio, sound) }
    refresh()
  }

  func selectSecond(id: String?) {
    if let id { files.isChosen(id, asSecond: true) }
    let tracks = list()
    // Pictures show only in the first place: the player has text alone for the second.
    wishes.picks.secondText = tracks.first { $0.type == .text && $0.id == id && !$0.isPictures }
    chooseSecond(in: tracks)
  }

  private func ask(for type: SkyTrackType, _ id: String) {
    // For another sound the engine opens the film anew. Where that begins at 0:00 the sound stays, and the list says so.
    guard asked[type] != id, type != .audio || isStreamsOwn || !backend.wouldBeginAgain else { return }
    if type == .audio, !isStreamsOwn, !backend.mayOpenAnew() {
      isSoundDue = true
      return
    }
    asked[type] = id
    if type == .text { files.want(id, asSecond: false) }
    if TrackIds.sideCarId(id) != nil {
      // AVPlayer would draw its own beside it.
      if isStreamsOwn { source?.select(.text, id: SkyTrack.offId, inAMoment: false) }
      return
    }
    if isStreamsOwn {
      // A stream's text that it has seen AVPlayer choose it takes for its own. It takes it off a moment later, and then
      // whatever plays.
      let isLate = type == .text && backend.engine.activeSubtitleTrackIndex != nil
      if isLate { backend.engine.clearSubtitle() }
      source?.select(type, id: id, inAMoment: isLate)
    } else if let number = TrackIds.engineId(id) {
      if type == .audio { backend.playsSound(number) }
      if type == .text { backend.engine.selectSubtitleTrack(index: number) }
    } else if type == .text {
      backend.engine.clearSubtitle()
    }
    if type == .text { cues.textIsAnother() }
  }

  private func chooseSecond(in tracks: [SkyTrack]) {
    let engine = backend.engine
    let second = wishes.second(in: tracks).flatMap { files.lost.contains($0) ? nil : $0 }
    // One track can't be both.
    let isBoth = tracks.contains { $0.type == .text && $0.selected && $0.id == second }
    files.want(isBoth ? nil : second, asSecond: true)
    if !isBoth, second.flatMap(TrackIds.sideCarId) != nil { return }
    let wanted = isStreamsOwn ? nil : second.flatMap(TrackIds.engineId)
    guard wanted != engine.activeSecondarySubtitleTrackIndex else { return }
    if let wanted { engine.selectSecondarySubtitleTrack(index: wanted) } else { engine.clearSecondarySubtitle() }
    cues.secondIsAnother()
  }

  /// Answers exactly once. The list with the file in it comes before a yes.
  func add(_ subtitle: SkySubtitle, then answer: @escaping @MainActor (Bool) -> Void) {
    files.add(subtitle, then: answer)
  }

  /// `chosen`: a file that somebody has just brought, and which shows by now.
  private func filesAreOthers(chosen: String?) {
    let all = files.tracks
    if let track = all.first(where: { $0.id == chosen }) {
      wishes.picks.text = .track(track)
      asked[.text] = track.id
    } else if case .track(let track) = wishes.picks.text, files.lost.contains(track.id) {
      wishes.picks.text = before
      asked[.text] = nil
    }
    refresh()
  }
}

extension SkyTrack {
  /// `place` counts from 1 among the tracks of its type.
  init(_ type: SkyTrackType, _ track: TrackInfo, place: Int, isPlaying: Bool) {
    let title = TrackLabel.title(track.name, id: track.id, language: track.language, codec: track.codec)
    let isText = type == .text
    self.init(
      type: type, id: isText ? TrackIds.text(track.id) : TrackIds.audio(track.id),
      label: TrackLabel.text(title: title, language: track.language, place: place), language: track.language,
      codec: TrackLabel.codec(track.codec), bitrate: track.bitrate > 0 ? Int(track.bitrate) : nil,
      channels: track.channels > 0 ? track.channels : nil, isDefault: track.isDefault,
      forced: track.isForced || isText && title.map(TrackTitle.isForced) == true,
      commentary: track.isCommentary || title.map(TrackTitle.isCommentary) == true,
      hearingImpaired: track.isHearingImpaired, external: track.isExternal, selected: isPlaying)
  }
}
