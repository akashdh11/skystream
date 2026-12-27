import AVFoundation
import AetherEngine
import SkyPlayerCore

/// Says why a film that AVPlayer reads from the server by itself can't go on: a part of it is missing, or the link has
/// run out in the middle. Whoever goes on from there needs the server's word and the place, and gets both as soon as
/// all that is loaded has been played.
///
/// Only a no counts. A server that is away, or slow, is `StandstillWatch`'s.
@MainActor
final class AetherGap {
  private unowned let backend: AetherBackend
  private var watch = GapWatch()
  private var asking: Task<Void, Never>?
  /// The one of the load before. The engine keeps it until the next one is there, and its gap is nobody's by then.
  private weak var old: AVPlayerItem?
  private var stalls: (any NSObjectProtocol)?
  private var isHolding = false
  /// Where the player seeks to, since when, when somebody has asked last, and the text of that moment. AVPlayer arrives
  /// only once it has all that is played there, and does not let go of a text that the viewer changes meanwhile.
  private var goal: (place: Double, since: Double, asked: Double, text: AetherHls.Text?)?

  init(_ backend: AetherBackend) {
    self.backend = backend
    stalls = NotificationCenter.default.addObserver(
      forName: AVPlayerItem.playbackStalledNotification, object: nil, queue: .main
    ) { [weak self] note in
      let item = note.object as? AVPlayerItem
      MainActor.assumeIsolated {
        guard let self, let item, item === self.backend.engine.currentAVPlayerItem else { return }
        self.watch.stalls(at: ProcessInfo.processInfo.systemUptime)
      }
    }
  }

  deinit { stalls.map(NotificationCenter.default.removeObserver) }

  /// `AetherBuffer` forgets: another item, a seek, the end.
  func forget() {
    watch = GapWatch()
    goal = nil
    asking?.cancel()
    asking = nil
  }

  func seeks(to place: Double) {
    forget()
    let now = ProcessInfo.processInfo.systemUptime
    if backend.hls.isAFilm { goal = (place, now, now, backend.hls.inQuestion) }
  }

  /// See `AetherSkips`. It has gone back, and not from a gap.
  func isSoughtByOthers() { if goal == nil { forget() } }

  /// A load begins.
  func leaves() {
    forget()
    old = backend.engine.currentAVPlayerItem
  }

  /// See `GapWatch`. Nil: the film stands where it can't go on, or it is something else.
  func place(behind time: Double) -> Double? { goal?.place ?? watch.gap(behind: time) }

  /// The bar needn't know that AVPlayer goes back before it gives up, see `GapWatch.held`.
  func holds(_ reading: inout BackendReading) {
    guard goal == nil, backend.isLoaded, backend.hls.isAFilm else { return }
    let time = Double(reading.snapshot.positionMs) / 1000
    guard let place = watch.held(at: time, now: ProcessInfo.processInfo.systemUptime) else {
      isHolding = false
      return
    }
    reading.snapshot.positionMs = Int64(milliseconds: place)
    // The app would count on from there.
    if reading.phase == .playing { reading.phase = .rebuffering }
    guard !isHolding else { return }
    isHolding = true
    // The next snapshot may be a second away.
    DispatchQueue.main.asyncAfter(deadline: .now() + GapWatch.longestHold) { [weak self] in
      MainActor.assumeIsolated { self?.backend.lookSoon() }
    }
  }

  /// What comes of a question.
  private enum Answer {
    case over(FailureMapper.Finding)
    /// AVPlayer waits for a text that the server hasn't got, and goes on as soon as that one is off.
    case waitsForText(String)
    /// It goes back for it, and is about to end the film.
    case goesBackForText(String)
    /// A seek waits for it. Once the text is off AVPlayer goes on in one of two cases, and in the other never, whatever
    /// it is told (27.3, by itself too). So the film opens anew at the place.
    case seeksForText(String)
  }

  /// `AetherBuffer` has asked the item how it stands.
  func hears(_ look: ItemLook, of item: AVPlayerItem) {
    guard item !== old, backend.engine.videoRoute == .remoteBypass, !backend.engine.isLive else { return }
    let now = ProcessInfo.processInfo.systemUptime
    let isOpening = !backend.isLoaded
    let step = watch.look(
      time: look.time, loaded: look.loaded, wantsPlay: isWanted, rate: backend.settings.rate, isOpening: isOpening,
      now: now)
    guard asking == nil else { return }
    let hls = backend.hls
    let text = hls.textInQuestion
    // A look is up to a second late.
    let ago = { (since: Double) in Date(timeIntervalSinceNow: since - now - 1) }
    switch step {
    case .nothing: break
    case .stands:
      // Until it has opened the item's clock may be anywhere.
      asks { [weak self, since = ago(watch.edgeSince), place = isOpening ? backend.place : look.loaded] in
        guard let finding = await self?.refusal(in: item.noes(), since: since, at: place) else { return nil }
        // AVPlayer plays on over a hole in the text, but asks for that part again and again. Its lines look the same.
        guard text != nil else { return .over(finding) }
        guard case .film(let finding) = await hls.missing(at: place) else { return nil }
        return .over(finding)
      }
    case .waits:
      guard let text, hls.isOn(text) else { break }
      // A server that says nothing has more time.
      asks { [since = ago(watch.movedAt), isLong = now - watch.movedAt >= 8] in
        guard await ItemLogLine.areInVain(item.noes(), since: since) || isLong else { return nil }
        return await hls.missing(at: look.time) == .text ? .waitsForText(text) : nil
      }
    case .goesBack(let place, let times):
      asks { [since = ago(watch.edgeSince)] in
        if text == nil, let finding = await ItemLogLine.refusal(in: item.noes(), since: since, twice: false) {
          return .over(finding)
        }
        let missing = await hls.missing(at: place)
        if case .film(let finding) = missing { return .over(finding) }
        if let text, missing == .text { return .goesBackForText(text) }
        // It would play this part for ever.
        return times < 3 ? nil : .over(FailureMapper.lostConnection)
      }
    }
  }

  /// The no that holds the film up at `place`.
  ///
  /// AVPlayer goes through the qualities and asks again, and that shows in its lines. But where its text is chosen in the
  /// first moment of a film that opens there, it may ask once for a part of the picture and of the sound, and then for
  /// nothing more (27.3). Then only the server knows whether any quality has that place.
  private func refusal(in noes: [ItemLogLine], since: Date, at place: Double) async -> FailureMapper.Finding? {
    if let finding = ItemLogLine.refusal(in: noes, since: since, twice: true) { return finding }
    guard ItemLogLine.refusal(in: noes, since: since, twice: false) != nil, !Task.isCancelled,
      watch.mayAskForAll(at: ProcessInfo.processInfo.systemUptime),
      case .film(let finding) = await backend.hls.missing(at: place, everywhere: true)
    else { return nil }
    return finding
  }

  /// While a seek of the player's is on its way.
  func looksAtTheSeek() {
    let now = ProcessInfo.processInfo.systemUptime
    guard asking == nil, let (place, since, asked, before) = goal, now - asked >= GapWatch.patience,
      let item = backend.engine.currentAVPlayerItem, item !== old
    else { return }
    goal?.asked = now
    let (hls, chosen) = (backend.hls, backend.hls.inQuestion)
    asks { [weak self, since = Date(timeIntervalSinceNow: since - now)] in
      let noes = await item.noes()
      let texts = [before, chosen?.id == before?.id ? nil : chosen].compactMap(\.self)
      if texts.isEmpty { return await self?.refusal(in: noes, since: since, at: place).map(Answer.over) }
      guard ItemLogLine.areInVain(noes, since: since) else { return nil }
      for text in texts {
        switch await hls.missing(at: place, with: text) {
        case .film(let finding): return .over(finding)
        case .text: return .seeksForText(text.id)
        case .nothing, .unknown: break
        }
      }
      return nil
    }
  }

  /// Until AVPlayer can play a film it doesn't matter whether somebody wants it to.
  private var isWanted: Bool { backend.wantsPlay || !backend.isLoaded }

  private func asks(_ why: @escaping @MainActor () async -> Answer?) {
    asking = Task { [weak self] in
      let answer = await why()
      guard !Task.isCancelled, let self else { return }
      asking = nil
      // Whoever has paused it meanwhile hears of the end when it goes on.
      switch answer {
      case .waitsForText(let text): backend.hls.loses(text)
      case .over(let finding) where isWanted: backend.isGivenUp(finding, isTheFilm: true)
      case .goesBackForText(let text) where isWanted:
        if backend.hls.isOn(text) { backend.opens(without: text) } else { backend.hls.loses(text) }
      // Who has paused it wants to see the place all the same, and who has changed the text sees neither.
      case .seeksForText(let text): backend.opens(without: text)
      default: break
      }
    }
  }
}

extension AVPlayerItem {
  /// What the servers have said no to.
  fileprivate func noes() async -> [ItemLogLine] {
    await withCheckedContinuation { answer in
      ItemLook.queue.async {
        answer.resume(
          returning: (self.errorLog()?.events ?? []).map {
            ItemLogLine(date: $0.date, address: $0.uri, code: $0.errorStatusCode, comment: $0.errorComment)
          })
      }
    }
  }
}
