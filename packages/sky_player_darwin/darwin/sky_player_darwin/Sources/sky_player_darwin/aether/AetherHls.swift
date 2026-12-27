import AVFoundation
import AetherEngine
import Combine
import SkyPlayerCore

/// HLS that AVPlayer reads from its server by itself: how it is opened, what each of AVPlayer's items is told, and the
/// qualities, sounds and subtitles to choose from.
///
/// The engine opens such a stream and moves its clock, and leaves the rest to us. AVPlayer's item can be another one at
/// any time, and a new one knows nothing of what was set on the old.
@MainActor
final class AetherHls: AetherPart, AetherTrackSource {
  /// What an item's playlist says, once it could be read.
  @MainActor
  private final class Contents {
    let item: AVPlayerItem
    let sounds: Renditions?
    let texts: Renditions?
    var ladder = QualityLadder([])
    /// Nil while nobody knows.
    var isSoundAlone: Bool?
    var isAllHevc = false
    /// The peak bitrates of the variants without a picture, in a stream that has one.
    var peaksOfSound: Set<Double> = []
    /// The peak bitrate of the variant that AVPlayer loads now.
    private(set) var bitrate: Double?
    /// The places in their groups. A type that isn't in it: nobody knows yet.
    private var places: [SkyTrackType: Int?] = [:]
    private var choices = 0
    /// How often one of AVPlayer's own texts may still be taken off. Whoever puts it on again each time wins.
    private var refusals = 5
    /// The captions that are read and that nobody sees, see `HiddenCaptions`. No text plays then.
    private(set) var unseen: Int?
    /// Where a choice was ours.
    private var chosen: Set<SkyTrackType> = []

    init(item: AVPlayerItem, sounds: Renditions?, texts: Renditions?) {
      (self.item, self.sounds, self.texts) = (item, sounds, texts)
    }

    /// On a slow line AVPlayer goes down to the sound, and back when the line is better.
    var hasNoPictureNow: Bool { isSoundAlone == true || bitrate.map(peaksOfSound.contains) == true }

    func renditions(_ type: SkyTrackType) -> Renditions? { type == .audio ? sounds : texts }

    /// The place of the one that plays, in its group.
    func playing(_ type: SkyTrackType) -> Int? { places[type] ?? nil }

    /// False too while nobody knows.
    var hasNoText: Bool { places[.text] == .some(nil) }

    /// Asks AVPlayer. `itChanged`: it has just said that another one plays, and somebody at a TV may have chosen it. Else
    /// its word counts only where we chose nothing: right behind a choice of ours it still names the one before.
    func look(itChanged: Bool) async {
      let before = choices
      let choice = await ItemChoice.take(at: item, sounds: sounds?.group, texts: texts?.group)
      bitrate = choice.bitrate
      let text = choice.text == unseen ? nil : choice.text
      for (type, place) in [(SkyTrackType.audio, choice.sound), (.text, text)]
      where itChanged && before == choices || !chosen.contains(type) {
        places[type] = .some(place)
      }
    }

    /// True: one of AVPlayer's own is on, not the one that was `asked` for, and has to go.
    func refusesAVPlayersOwn(asked: Int?) -> Bool {
      guard let place = playing(.text), place != asked, texts?.all[place].isAVPlayersOwn == true, refusals > 0 else {
        return false
      }
      refusals -= 1
      return true
    }

    /// Nil: none. False: there is no such one.
    func has(_ place: Int?, _ type: SkyTrackType) -> Bool {
      guard let group = renditions(type)?.group else { return false }
      return place.map(group.options.indices.contains) ?? true
    }

    func select(_ place: Int?, _ type: SkyTrackType) {
      guard let group = renditions(type)?.group, has(place, type), places[type] != .some(place) else { return }
      places[type] = .some(place)
      choices += 1
      chosen.insert(type)
      if type == .text { unseen = nil }
      item.select(place.map { group.options[$0] }, in: group)
    }

    /// Only where no text plays.
    func reads(unseen isOn: Bool) {
      guard let texts, isOn != (unseen != nil), playing(.text) == nil else { return }
      let place = isOn ? HiddenCaptions.place(in: texts.all) : nil
      guard place != unseen else { return }
      unseen = place
      choices += 1
      chosen.insert(.text)
      item.select(place.map { texts.group.options[$0] }, in: texts.group)
    }
  }

  private struct Renditions {
    let group: AVMediaSelectionGroup
    let all: [HlsStream.Rendition]
  }

  typealias Text = (id: String, rendition: HlsStream.Rendition)

  /// Where a playlist doesn't say that it is sound alone: so long after the start a picture would have shown itself.
  private static let secondsUntilAPicture = 5.0
  /// Asked for another text while one shows, AVPlayer reads its playlist and none of its parts: no line comes for as
  /// long as what is loaded plays (iOS 27.3). Behind a moment without any text it reads them at once.
  private static let nanosecondsWithoutText: UInt64 = 200_000_000
  /// `AVPlayerItem` wants a size, and only the height is meant.
  private static let anyWidth = 100_000.0

  private unowned let backend: AetherBackend
  private let text = AetherHlsText()
  private var isOutside = false
  /// The lines in the view that the limit was worked out for.
  private var limitedFor: Int?

  private var request: SkyOpenRequest?
  /// Nil for what doesn't count as HLS, also where the engine finds out that it is.
  private(set) var plan: HlsLoadPlan?
  /// Why nobody may open it, where there is no plan for it. An engine that opens it all the same gives a secret away.
  private(set) var refusal: FailureMapper.Finding?
  /// With a `refusal`: it has played, and only its server is away. The engine still has the old film.
  private(set) var isAway = false
  /// Its playlist without a last line, if somebody has looked at it before this load.
  private(set) var list: HlsProbe.List?
  private var look: Task<HlsProbe.Answer?, Never>?
  /// It has played, and this load tries once more.
  private var isAgain = false
  /// An earlier look in this open was answered.
  private var wasLetIn = false
  /// Whether the source has a picture in its first part. Asked once: each load of an open has the same source.
  private var insight: Task<HlsPartHead.Picture?, Never>?

  /// AVPlayer's item on this route. What it has to offer is known only a moment later.
  private var item: AVPlayerItem?
  /// The film's length by its playlists. AVPlayer's own goes by what it has loaded once it plays, and takes a sound that
  /// runs on behind the picture for the film: 30 s of one that it ends after 18 (27.3). Where it seeks to stays right.
  private(set) var length: Double?
  private var lengths: NSKeyValueObservation?
  private var contents: Contents?
  private var reading: Task<Void, Never>?
  private var waiting: [CheckedContinuation<Void, Never>] = []
  /// The quality that the viewer picked, as it was listed then.
  private var pickedQuality: SkyTrack?
  /// The sound and the text that `AetherTracks` asked for. It says each once, and a new item needs them again.
  private var asked: [SkyTrackType: String] = [:]
  /// The last text that this item was told to show. One that was taken off since may still end it.
  private var lastText: Text?
  /// The texts that the server has refused in this film. Nobody but the viewer chooses them again.
  private(set) var lost: Set<String> = []
  /// Of the source, whichever load of it plays.
  private var hidden = HiddenCaptions()
  /// What AVPlayer's item has to offer, while it can't play yet.
  private var coming: Contents?
  /// The text that comes in a moment, by its place in the group.
  private var nextText: (place: Int?, coming: Task<Void, Never>)?
  /// A film without a last line in its playlist stands where that ends.
  private var isAtItsEnd = false
  private var lastLook: Task<Void, Never>?
  /// So long its playlist was at the last look at its end, in whichever load of this open that was.
  private var knownLength: Double?
  /// It was opened as a film, and AVPlayer finds no end.
  private var isEndless = false
  private var sinks: Set<AnyCancellable> = []

  init(_ backend: AetherBackend) {
    self.backend = backend
    text.onCues = { [weak backend] in backend?.tracks.cues.take($0) }
    text.takesUnseen = { [weak self] in self?.takesUnseen($0) == true }
    text.isChosen = { [weak self] in self?.contents?.playing(.text) != nil }
    // In the same turn, and not at `itemDidChange`: AVPlayer begins to load right behind this.
    backend.engine.$currentAVPlayerItem.sink { [weak self] in self?.begins($0) }.store(in: &sinks)
    for name in [AVPlayerItem.newAccessLogEntryNotification, AVPlayerItem.mediaSelectionDidChangeNotification] {
      NotificationCenter.default.publisher(for: name)
        .receive(on: DispatchQueue.main)
        .sink { [weak self] note in
          MainActor.assumeIsolated {
            guard let self, let contents = self.contents, note.object as? AVPlayerItem === contents.item else { return }
            Task {
              await contents.look(itChanged: name == AVPlayerItem.mediaSelectionDidChangeNotification)
              guard contents === self.contents else { return }
              self.takesOffAVPlayersOwn(in: contents)
              self.backend.tracks.refresh()
            }
          }
        }
        .store(in: &sinks)
    }
  }

  // MARK: - loads

  func willLoad(_ load: SkyLoad, _ options: inout LoadOptions) {
    let known = load.request.source == request?.source ? insight : nil
    // Or `end` would take it back.
    if known != nil { insight = nil }
    let isSame = load.hasPlayed && load.request.source == request?.source
    let (lost, length) = isSame ? (lost, knownLength) : ([], nil)
    if !isSame { hidden = HiddenCaptions() }
    let wasLetIn = isSame && wasLetIn
    end()
    (request, insight, self.lost, knownLength) = (load.request, known, lost, length)
    self.wasLetIn = wasLetIn
    if case .track(let quality) = load.picks.video { pickedQuality = quality }
    let source = load.request.source
    let isOutside = backend.tracks.isOutside
    isAgain = load.hasPlayed && (load.timeToAsk >= 1 || isOutside)
    let isCounted = load.hasPlayed && backend.live.hasStood
    if HlsLoadPlan.needsALook(source, isAgain: isAgain || isCounted, isOutside: isOutside) {
      // The engine gives a file's server so long as well, and AVPlayer had it for a new try before anybody looked. Near
      // the end of the minute the rest of it is AVPlayer's, but for a picture that is outside: a try in vain would close
      // its window.
      let seconds: Double =
        if source.format != .hls || isOutside && !isAgain { 15 } else if isAgain {
          min(15, max(load.timeToAsk, isOutside ? 5 : 0))
        } else { load.hasPlayed ? 2 : 5 }
      look = Task { await HlsProbe.look(at: source, seconds: seconds) }
    }
  }

  /// Right before the engine opens the source, also when it does so once more. It may take 15 seconds. After it, look
  /// for a `refusal`.
  func looksAhead() async {
    guard plan == nil, let request, look != nil || request.source.format == .hls else { return }
    let look = look
    let answer = await look?.value ?? nil
    // Another load may have come meanwhile.
    guard plan == nil, self.look == look, self.request == request else { return }
    list = answer?.list
    if isEndless {
      var source = request.source
      source.isLiveHint = true
      plan = HlsLoadPlan(source, budget: request.budget, answer: answer)
      if plan == nil { refusal = answer?.failure ?? FailureMapper.lostConnection }
      return
    }
    let verdict = HlsLoadPlan.verdict(
      on: request.source, budget: request.budget, answer: answer, isAgain: isAgain, isOutside: backend.tracks.isOutside,
      wasLetIn: wasLetIn)
    if answer?.isPlaylist != nil { wasLetIn = true }
    switch verdict {
    case .plan(let plan): self.plan = plan
    case .somethingElse: break
    case .refused(let finding, let isAway): (refusal, self.isAway) = (finding, isAway)
    }
  }

  /// Where to open it. Nil for what doesn't count as HLS: `options` stay as they are then.
  func address(_ options: inout LoadOptions) -> URL? {
    guard let plan else { return nil }
    options.httpHeaders = plan.headers
    options.nativeRemoteHLS = plan.goesToAVPlayer
    // With its own decoders the engine would read the stream itself, and there are no qualities to choose from there.
    options.preferredDecodePath = .automatic
    if plan.isLive {
      options.isLive = true
      options.dvrWindowSeconds = plan.buffers.dvrWindowSeconds
      options.liveRebufferResumeSeconds = plan.buffers.liveRebufferResumeSeconds
    }
    return plan.url
  }

  /// The engine's `load` is through before AVPlayer has read a byte. Comes back once the item can play and all of its
  /// tracks are known, or once there is nothing more to wait for.
  func knowsItsItem() async {
    let engine = backend.engine
    // The player's own item: the engine tells of a new one only a moment later.
    guard engine.videoRoute == .remoteBypass else { return }
    if contents == nil || contents?.item !== engine.currentAVPlayer?.currentItem {
      await withCheckedContinuation { waiting.append($0) }
    }
    if let item { await measures(item) }
  }

  /// It was opened as a film, and has turned out to go on without an end. True: open it anew, as what it is.
  func isAChannelAfterAll() -> Bool {
    guard let item = contents?.item, item.duration.isIndefinite, !backend.engine.isLive, let request else {
      return false
    }
    isEndless = true
    // It may be a film all the same, and only its playlist tells. Nobody has read that where its address didn't look
    // like one, or its server was silent then.
    if plan?.answer?.isPlaylist != true { look = Task { await HlsProbe.look(at: request.source) } }
    plan = nil
    return true
  }

  /// AVPlayer or the engine has failed. True: open it anew, there is another way.
  func hasAnotherWay(after error: PlaybackErrorInfo?) -> Bool {
    stopWaiting()
    guard let budget = request?.budget,
      let other = plan?.otherWay(afterDomain: error?.underlyingDomain, code: error?.underlyingCode, budget: budget)
    else { return false }
    plan = other
    return true
  }

  func end() {
    stopWaiting()
    look?.cancel()
    insight?.cancel()
    reading?.cancel()
    lastLook?.cancel()
    forgetNextText()
    text.leave()
    (insight, lastLook, isAtItsEnd) = (nil, nil, false)
    (knownLength, isEndless, wasLetIn) = (nil, false, false)
    (request, plan, refusal, isAway, look, list) = (nil, nil, nil, false, nil, nil)
    (item, contents, reading, pickedQuality, asked) = (nil, nil, nil, nil, [:])
    (coming, lastText, lost) = (nil, nil, [])
    (length, lengths) = (nil, nil)
  }

  private func stopWaiting() {
    let all = waiting
    waiting = []
    for one in all { one.resume() }
  }

  // MARK: - each new item

  private func begins(_ item: AVPlayerItem?) {
    guard let item, let request, backend.engine.videoRoute == .remoteBypass else {
      reading?.cancel()
      forgetNextText()
      text.leave()
      (self.item, contents, coming) = (nil, nil, nil)
      (length, lengths) = (nil, nil)
      // Another route has it now, or none.
      if item != nil { stopWaiting() }
      return
    }
    guard item !== self.item else { return }
    forgetNextText()
    (self.item, coming, lastText) = (item, nil, nil)
    let isLive = backend.engine.isLive
    (length, lengths) = (nil, nil)
    item.preferredForwardBufferDuration =
      BypassBufferPlan(request.budget, isLive: isLive).preferredForwardBufferSeconds
    limit(item)
    // Else it follows the phone's own settings for captions and languages, and takes our choice back.
    backend.engine.currentAVPlayer?.appliesMediaSelectionCriteriaAutomatically = false
    // Before any subtitle is selected, or AVPlayer draws its first line.
    isOutside = backend.tracks.isOutside
    if isOutside { text.leave() } else { text.join(item) }
    reading?.cancel()
    reading = Task { [weak self] in
      async let sounds = Self.renditions(.audible, of: item.asset)
      async let texts = Self.renditions(.legible, of: item.asset)
      let contents = await Contents(item: item, sounds: sounds, texts: texts)
      guard !Task.isCancelled else { return }
      self?.choosesFirst(from: contents)
      let variants = (try? await (item.asset as? AVURLAsset)?.load(.variants)) ?? []
      contents.ladder = QualityLadder(variants.filter(\.hasDecoder).map(QualityLadder.Variant.init))
      if self?.item === item { self?.limit(item) }
      contents.isAllHevc = HlsStream.isAllHevc(variants.compactMap(\.videoAttributes).flatMap(\.codecTypes))
      contents.isSoundAlone = HlsStream.isSoundAlone(
        variants.map { (hasSound: $0.audioAttributes != nil, hasPicture: $0.videoAttributes != nil) })
      if contents.isSoundAlone == false {
        // One that says nothing at all may have a picture.
        let sounds = variants.lazy.filter { $0.videoAttributes == nil && $0.audioAttributes != nil }
        contents.peaksOfSound = Set(sounds.compactMap(\.peakBitRate))
      }
      await contents.look(itChanged: false)
      for await status in item.statuses where status != .unknown { break }
      // Where it can't play, the engine says why.
      guard !Task.isCancelled, item.status == .readyToPlay else { return }
      // Nothing may wait in between: the first line comes right behind this, and `knows` clears what was there before.
      self?.knows(contents)
      await contents.look(itChanged: false)
      if !Task.isCancelled { self?.backend.tracks.refresh() }
    }
  }

  /// `knowsItsItem` asks for the first time.
  private func followsTheLength(of item: AVPlayerItem) {
    lengths = item.observe(\.duration) { [weak self] item, _ in Task { await self?.measures(item) } }
  }

  private func measures(_ item: AVPlayerItem) async {
    guard let end = await item.end(), item === self.item, end != length else { return }
    length = end
    backend.lookSoon()
  }

  private static func renditions(_ kind: AVMediaCharacteristic, of asset: AVAsset) async -> Renditions? {
    guard let group = try? await asset.loadMediaSelectionGroup(for: kind), !group.options.isEmpty else { return nil }
    var all: [HlsStream.Rendition] = []
    for option in group.options {
      all.append(await HlsStream.Rendition(option, isDefault: option == group.defaultOption))
    }
    return Renditions(group: group, all: all)
  }

  /// Before AVPlayer has loaded any of the picture. A text that is chosen while it goes over to a better quality is read
  /// only from where the old one was loaded to: a film that began had no line for its first half minute (iOS 27.3).
  private func choosesFirst(from contents: Contents) {
    guard contents.item === item else { return }
    coming = contents
    for type in [SkyTrackType.audio, .text] {
      guard let id = asked[type] ?? backend.tracks.first(type, of: tracks(in: contents)) else { continue }
      asked[type] = id
      if type == .text { remembers(id, in: contents) }
      contents.select(TrackIds.engineId(id), type)
    }
    looksForHiddenCaptions(in: contents)
  }

  /// The system's settings for captions can put one of AVPlayer's own on in the middle of a film. No list has it, so
  /// the viewer couldn't take it off: back to what was asked for. At a TV somebody may have chosen it.
  private func takesOffAVPlayersOwn(in contents: Contents) {
    let place = asked[.text].flatMap(TrackIds.engineId)
    guard !backend.tracks.isOnTv, contents.refusesAVPlayersOwn(asked: place) else { return }
    text.forget()
    contents.select(place, .text)
    looksForHiddenCaptions(in: contents)
  }

  /// What AVPlayer reads it also draws, in the small window and on a TV.
  private func looksForHiddenCaptions(in contents: Contents) {
    contents.reads(unseen: !hidden.isFound && !isOutside && nextText == nil)
  }

  private func takesUnseen(_ lines: [[LegibleCues.Run]]) -> Bool {
    guard let contents = contents ?? coming else { return false }
    // Behind the first of them one more may be on its way.
    guard contents.unseen != nil else { return hidden.isFound && contents.hasNoText }
    if hidden.read(lines) {
      contents.reads(unseen: false)
      backend.tracks.refresh()
    }
    return true
  }

  private func knows(_ contents: Contents) {
    guard contents.item === item else { return }
    (self.contents, coming) = (contents, nil)
    if let pickedQuality { self.pickedQuality = TrackChoice.find(pickedQuality, in: contents.ladder.tracks) }
    limit(contents.item)
    for (type, id) in asked { choose(type, id, in: contents) }
    // Only now it shows whether there is a text.
    text.asks()
    lookForAPicture(in: contents)
    followsTheLength(of: contents.item)
    backend.tracks.source = self
    stopWaiting()
  }

  // MARK: - sound alone

  /// Where its playlist says nothing of one. In the app a picture that is named and doesn't come is missed by the policy.
  /// Outside nobody sees that it is missing. A channel the engine itself takes away from AVPlayer then.
  private func lookForAPicture(in contents: Contents) {
    guard contents.isSoundAlone == nil || contents.isSoundAlone == false && isOutside && !backend.engine.isLive else {
      return
    }
    let item = contents.item
    Task { [weak self] in
      try? await Task.sleep(for: .seconds(Self.secondsUntilAPicture))
      guard let self, let contents = self.contents, contents.item === item else { return }
      let picture = isShowingNothing(in: contents) ? await looksInside() : .there
      // The picture may have come meanwhile, or the engine reads the stream by itself now.
      guard let contents = self.contents, contents.item === item else { return }
      let (isShowingNothing, isOnTv) = (isShowingNothing(in: contents), backend.tracks.isOnTv)
      // On a TV the item may say as little of a film that is fine, and on a slow line of one that has a sound alone too.
      let isMissing = picture == .there && !isOnTv && contents.isSoundAlone == nil
      if isShowingNothing, isMissing || picture == .hidden && contents.isAllHevc {
        return backend.isGivenUp(FailureMapper.noPicture)
      }
      guard contents.isSoundAlone == nil, !isOnTv else { return }
      contents.isSoundAlone = isShowingNothing
      backend.lookSoon()
    }
  }

  /// Where a master names a picture the item has its size, whether it comes or not.
  private func isShowingNothing(in contents: Contents) -> Bool {
    let item = contents.item
    return (contents.isSoundAlone == false || item.presentationSize == .zero)
      && !item.tracks.contains { $0.assetTrack?.mediaType == .video }
  }

  /// AVPlayer says nothing of a picture that it can't show, so the stream has to.
  private func looksInside() async -> HlsPartHead.Picture? {
    guard let source = request?.source else { return nil }
    let (url, headers) = (plan?.url ?? source.url, plan?.headers ?? RequestHeaders.fields(for: source))
    let look = insight ?? Task { await HlsProbe.picture(at: url, headers: headers) }
    insight = look
    let picture = await look.value
    // Nobody could tell: the next load may ask again.
    if picture == nil, insight == look { insight = nil }
    return picture
  }

  func complete(_ reading: inout BackendReading) {
    // The engine counts only the bytes that it reads itself. How far AVPlayer has loaded shows as well that something
    // comes, also while it opens a stream.
    let engine = backend.engine
    if engine.videoRoute == .remoteBypass { reading.bytes = Int64(milliseconds: engine.bufferedPosition) }
    guard contents != nil else { return }
    reading.hasPlaylist = true
    if contents?.hasNoPictureNow == true { reading.needsPicture = false }
  }

  // MARK: - what the server refuses

  private func remembers(_ text: String, in contents: Contents) {
    guard let place = TrackIds.engineId(text), contents.has(place, .text), let one = contents.texts?.all[place],
      one.name != nil
    else { return }
    lastText = (text, one)
  }

  /// One that AVPlayer reads from the server by itself.
  var isAFilm: Bool { plan?.goesToAVPlayer == true && !backend.engine.isLive }

  /// AVPlayer ends a film for a text that isn't there, too, and says the same as for a picture. Nil: it had none to show.
  var textInQuestion: String? { inQuestion?.id }
  var inQuestion: Text? { isAFilm ? lastText : nil }

  /// The film may wait for it.
  func isOn(_ text: String?) -> Bool { text != nil && asked[.text] == text }

  /// What the server refuses of the film at `place`, with `text`, or with the one that is in question now.
  func missing(
    at place: Double, with text: Text? = nil, everywhere: Bool = false, seconds: Double = 8
  ) async -> HlsProbe.Missing {
    guard let plan else { return .unknown }
    let contents = contents ?? coming
    let sound = contents?.playing(.audio).flatMap { contents?.sounds?.all[$0] }
    return await HlsProbe.missing(
      at: place, of: plan.url, headers: plan.headers, sound: sound, text: (text ?? lastText)?.rendition,
      everywhere: everywhere, seconds: seconds)
  }

  /// The server hasn't got it. Where it is still on, another one comes, or none.
  func loses(_ text: String) {
    lost.insert(text)
    guard isOn(text) else { return }
    asked[.text] = nil
    if let coming { return choosesFirst(from: coming) }
    backend.tracks.losesTheText()
    // Beside a file nobody has asked for another one, and AVPlayer would go on waiting for this one.
    if asked[.text] == nil, let contents { choose(.text, SkyTrack.offId, in: contents) }
  }

  /// The viewer wants it, so it gets another try.
  func isChosen(_ text: String) { lost.remove(text) }

  // MARK: - tracks

  var tracks: [SkyTrack] { contents.map(tracks(in:)) ?? [] }

  private func tracks(in contents: Contents) -> [SkyTrack] {
    let loading = contents.bitrate.flatMap(contents.ladder.track(loading:))
    let qualities = contents.ladder.tracks.map { track in
      var track = track
      track.selected = track.id == loading
      return track
    }
    return qualities + HlsStream.sounds(contents.sounds?.all ?? [], selected: contents.playing(.audio))
      + HlsStream.texts(
        contents.texts?.all ?? [], selected: nextText?.place ?? contents.playing(.text), hidden: hidden.isFound)
  }

  func select(_ type: SkyTrackType, id: String, inAMoment: Bool) {
    if type == .video {
      pickedQuality = contents?.ladder.tracks.first { $0.id == id }
      if let item = contents?.item { limit(item) }
    } else {
      asked[type] = id
      if let contents { choose(type, id, in: contents, inAMoment: inAMoment) }
    }
    backend.tracks.refresh()
  }

  private func choose(_ type: SkyTrackType, _ id: String, in contents: Contents, inAMoment isLate: Bool = false) {
    let place = TrackIds.engineId(id)
    guard place != nil || id == SkyTrack.offId, contents.has(place, type) else { return }
    guard type == .text else { return contents.select(place, type) }
    let old = contents.playing(.text)
    remembers(id, in: contents)
    // Asked for once more, its lines would be gone, and none comes a second time.
    guard old != place || nextText != nil else { return }
    text.forget()
    let before = nextText?.place ?? old ?? contents.unseen
    forgetNextText()
    if isLate || place != nil && before != nil && before != place { return change(to: place, in: contents) }
    contents.select(place, .text)
    looksForHiddenCaptions(in: contents)
    // Behind it, or it would ask for the old one.
    text.asks()
  }

  private func change(to place: Int?, in contents: Contents) {
    contents.reads(unseen: false)
    contents.select(nil, .text)
    let coming = Task { [weak self] in
      try? await Task.sleep(nanoseconds: Self.nanosecondsWithoutText)
      guard !Task.isCancelled, let self else { return }
      nextText = nil
      contents.select(place, .text)
      looksForHiddenCaptions(in: contents)
      text.asks()
      backend.tracks.refresh()
    }
    nextText = (place, coming)
  }

  private func forgetNextText() {
    nextText?.coming.cancel()
    nextText = nil
  }

  /// AVPlayer chooses by itself below a limit: what the app allows, and no more than covers the screen. Lifted, it begins
  /// at once to load something better for the place where the film stands. Lowered, it still shows the better picture that
  /// it has.
  private func limit(_ item: AVPlayerItem) {
    let view = backend.linesInView
    limitedFor = view
    let ladder = [contents, coming].compactMap(\.self).first { $0.item === item }?.ladder ?? QualityLadder([])
    let limit =
      if let pickedQuality {
        QualityLadder.Limit(height: pickedQuality.height, peak: pickedQuality.bitrate)
      } else {
        // How large the picture on a TV is, nobody says.
        ladder.limit(
          wanted: request?.preferences.maxVideoHeight, screen: backend.tracks.isOnTv ? nil : Screens.lines, view: view)
      }
    let peak = Double(limit.peak ?? 0)
    let size = limit.height.map { CGSize(width: Self.anyWidth, height: Double($0)) } ?? .zero
    // The bitrate comes last. Of a film that is loaded to its end AVPlayer loads something better only when that changes
    // (27.3).
    if item.preferredMaximumResolution != size { item.preferredMaximumResolution = size }
    if item.preferredPeakBitRate != peak { item.preferredPeakBitRate = peak }
  }

  /// Anew at the return: one that is there already leaves the line on the picture that AVPlayer has just drawn.
  func isOutside(_ isOutside: Bool) {
    // A TV has another size than the device's screen.
    if let item { limit(item) }
    guard isOutside != self.isOutside else { return }
    self.isOutside = isOutside
    if isOutside {
      contents?.reads(unseen: false)
      text.leave()
    }
    guard let item else { return }
    if !isOutside { text.join(item) }
    guard let contents, contents.item === item else { return }
    if !isOutside {
      takesOffAVPlayersOwn(in: contents)
      looksForHiddenCaptions(in: contents)
    }
    lookForAPicture(in: contents)
  }

  func look(at reading: SkyReading, now: Double) {
    text.isStanding = reading.shown.paused
    if let item, backend.linesInView != limitedFor { limit(item) }
    isAtItsEnd = reading.isAtItsListsEnd
    if isAtItsEnd, lastLook == nil, let request {
      asksForMore(behind: Double(reading.shown.durationMs) / 1000, of: request.source)
    }
  }

  /// See `AetherSkips`. What the server is being asked is about the end that it has left.
  func isSoughtByOthers() { isAtItsEnd = false }

  /// An end leads to the next episode, and a gap looks the same: a stream whose encoder is away, or one that AVPlayer
  /// has lost. So the server is asked once more.
  private func asksForMore(behind length: Double, of source: SkySource) {
    lastLook = Task { [weak self] in
      let answer = await HlsProbe.look(at: source)
      guard let self, !Task.isCancelled else { return }
      lastLook = nil
      // It may have gone on by itself.
      guard isAtItsEnd, let answer else { return }
      defer { knownLength = answer.length ?? knownLength }
      switch answer.rest(
        behind: length, opened: plan?.answer, known: knownLength, isKnownFilm: backend.source?.isKnownFilm == true)
      {
      case .nothing: backend.isAtItsEnd()
      case .more: backend.isGivenUp(FailureMapper.lostConnection)
      case .channel:
        backend.live.isFoundOut()
        backend.isGivenUp(FailureMapper.lostConnection)
      case .unknown(let finding): backend.isGivenUp(finding)
      }
    }
  }

  func apply(_ settings: SkySettings, insteadOf old: SkySettings) {
    text.showsEarlier(bySeconds: Double(-settings.subtitleDelayMs) / 1000)
  }
}

extension AVPlayerItem {
  /// The status now, and each change. (The `values` of its publisher miss the change to "ready".)
  fileprivate var statuses: AsyncStream<Status> {
    AsyncStream { stream in
      let watch = observe(\.status, options: [.initial, .new]) { item, _ in stream.yield(item.status) }
      stream.onTermination = { _ in watch.invalidate() }
    }
  }
}

extension AVMediaSelectionOption {
  /// iOS and macOS 27 write down themselves what is spoken, and offer that with every stream that has no text in the
  /// viewer's language. While it is on, the device listens along. Not `.machineGenerated`: a playlist may say that of a
  /// text of its own.
  private static let writtenByTheSystem = AVMediaCharacteristic("com.apple.machine-generated")

  fileprivate var isWrittenByTheSystem: Bool { hasMediaCharacteristic(Self.writtenByTheSystem) }

  /// Where no playlist says anything of captions, AVPlayer takes it that there are some, and mostly there are none.
  /// Those that a playlist names always have a `NAME`.
  fileprivate func isAGuess(name: String?) -> Bool {
    mediaType == .closedCaption && name == nil && extendedLanguageTag == nil
  }
}

extension HlsStream.Rendition {
  @MainActor
  fileprivate init(_ option: AVMediaSelectionOption, isDefault: Bool) async {
    var name: String?
    for item in option.commonMetadata where item.identifier?.rawValue == "m3u8/NAME" {
      name = try? await item.load(.stringValue)
    }
    self.init(
      name: name, language: option.extendedLanguageTag, isDefault: isDefault,
      isForced: option.hasMediaCharacteristic(.containsOnlyForcedSubtitles),
      isForTheDeaf: option.hasMediaCharacteristic(.transcribesSpokenDialogForAccessibility),
      describesThePicture: option.hasMediaCharacteristic(.describesVideoForAccessibility),
      isAVPlayersOwn: option.isWrittenByTheSystem, isAGuess: option.isAGuess(name: name))
  }
}

extension QualityLadder.Variant {
  fileprivate init(_ variant: AVAssetVariant) {
    let video = variant.videoAttributes
    let size = video?.presentationSize ?? .zero
    let codec = video?.codecTypes.first.map(Self.name)
    let hdr: String? =
      switch video?.videoRange {
      case _ where codec?.hasPrefix("dvh") == true: "dv"
      case .pq?: "hdr10"
      case .hlg?: "hlg"
      default: nil
      }
    self.init(
      width: size.width > 0 ? Int(size.width) : nil, height: size.height > 0 ? Int(size.height) : nil,
      peakBitrate: variant.peakBitRate.flatMap { Int(exactly: $0.rounded()) },
      frameRate: video?.nominalFrameRate.flatMap { $0 > 0 ? $0 : nil },
      codec: codec, hdr: hdr)
  }

  /// Four letters in one number, such as `hvc1`.
  private static func name(_ code: CMVideoCodecType) -> String {
    let bytes = (0..<4).map { UInt8(truncatingIfNeeded: code >> (24 - 8 * UInt32($0))) }
    return String(decoding: bytes, as: UTF8.self)
  }
}

extension AVAssetVariant {
  /// Without a decoder of the device's own for it AVPlayer leaves AV1 out, and nobody gets to see it.
  fileprivate var hasDecoder: Bool {
    videoAttributes?.codecTypes.contains(kCMVideoCodecType_AV1) != true
      || VTIsHardwareDecodeSupported(kCMVideoCodecType_AV1)
  }
}
