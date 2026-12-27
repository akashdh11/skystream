import Foundation

/// Fetches the subtitle files beside a film. `SubtitleStore` does.
@MainActor
public protocol SubtitleFetching: AnyObject {
  /// `isWanted`: asked before a server is asked once more.
  func file(
    for subtitle: SkySubtitle, charset: String?, isWanted: @escaping @MainActor @Sendable () -> Bool,
    then answer: @escaping @MainActor (URL?) -> Void)
  func clear()
}

extension SubtitleStore: SubtitleFetching {}

/// What of a film plays on mpv: its picture, its sound and its subtitles, from the viewer's choice or by their wishes.
///
/// mpv says yes to whatever is set, and only its next list tells what came of it. So here stands what is wanted, and
/// after each list what differs from it is set. What mpv can't play is given up, and then something else is wanted.
@MainActor
final class MpvFilmTracks {
  enum News {
    case tracks([SkyTrack])
    case cues([SkyCue], second: [SkyCue]?)
    case decoder(String, SkyTrackType, isHardware: Bool)
    /// It has pictures or sounds, and mpv can play none of them. Before the film counts as open, where it is so then.
    case unplayable
    /// mpv hasn't read the film again for a track that it was told to play, and has it only from where the loaded part
    /// ends. `place`: where the film was then, in seconds.
    case farOff(place: Double)
    /// To whoever brought a file.
    case answer(Bool, @MainActor (Bool) -> Void)
  }

  /// Hears of what is new for the viewer.
  var tell: (News) -> Void = { _ in }
  /// Called behind news that came from the store. mpv has nothing to say then, and in a pause nobody looks.
  var hasToldLate: () -> Void = {}

  private struct File {
    enum Stand: Equatable { case apart, coming, inMpv }

    var listed: MpvTracks.File
    var stand = Stand.apart
    /// What it was read with.
    var charset: String?
    /// For one that `add` brings: not in the list before mpv has read it.
    var answer: (@MainActor (Bool) -> Void)?
    /// How often a subtitle had been chosen by then. A later choice wins.
    var choices = 0
  }

  /// Nobody can see a picture, so mpv has none meanwhile. The viewer's list doesn't show it.
  var isOutOfSight = false {
    didSet { if isOutOfSight != oldValue { arrange() } }
  }
  /// mpv reads nothing of a channel twice.
  var isLive = false
  /// It is so, and mpv goes by the sound alone.
  private(set) var hasNoPicture = false

  private let talk: MpvTalk
  private let store: any SubtitleFetching
  /// Whether the device has a decoder of its own for a codec.
  private let decodes: (String) -> Bool
  /// How high a picture gets on the screen.
  private let screen: () -> Int?

  // The film.
  private var film = 0
  private var source: URL?
  private var preferences = SkyPreferences()
  /// As the film began: another screen in the middle of it isn't worth the break of a new quality.
  private var lines: Int?
  private var isOpen = false
  /// As the viewer chose, by their ids. Without one the preferences decide.
  private var chosen: [SkyTrackType: String] = [:]
  /// What was chosen before, for when mpv can't play the new one.
  private var before: [SkyTrackType: String] = [:]
  private var second: String?
  private var choices = 0
  private var files: [File] = []
  /// Their ids: mpv couldn't play them, or they couldn't be had.
  private var givenUp: Set<String> = []
  /// What mpv took by itself.
  private var own: Set<String> = []
  private var gammas: [Int: String] = [:]
  private var hasClosedReferences = false

  // mpv.
  private var list = MpvTracks()
  private var seen: MpvValue?
  /// What was set last. The list may not say so yet.
  private var ordered: [String: String] = [:]
  private var questions = 0
  private var whenSettled: [@MainActor () -> Void] = []

  // What the viewer was told.
  private var told: [SkyTrack]?
  private var shown: (first: [CueText], second: [CueText]?) = ([], nil)
  private var toldDecoders: [SkyTrackType: String] = [:]

  private var decoderMode = SkyDecoderMode.auto
  private var charset: String?
  private var subtitleDelayMs: Int64 = 0
  private var assRendering = SkyAssRendering.fileStyle

  /// The decoders of what plays.
  var decoders: [SkyTrackType: String] { list.decoders }

  init(
    _ talk: MpvTalk, store: any SubtitleFetching, screen: @escaping () -> Int?, decodes: @escaping (String) -> Bool
  ) {
    self.talk = talk
    self.store = store
    self.screen = screen
    self.decodes = decodes
  }

  // MARK: - the film comes and goes

  /// Another film, or none.
  func begin(_ load: SkyLoad?) {
    film += 1
    let waiting = files.compactMap(\.answer)
    // A film that is loaded once more finds its files again.
    if load?.request.source.url != source || load == nil { store.clear() }
    source = load?.request.source.url
    preferences = load?.request.preferences ?? SkyPreferences()
    lines = load == nil ? nil : screen()
    isOpen = false
    isLive = load?.request.source.isLiveHint == true
    (chosen, before, second, choices) = ([:], [:], nil, 0)
    let subtitles = (load?.request.source.subtitles ?? []) + (load?.picks.added ?? [])
    files = subtitles.enumerated().map { File(listed: .init(index: $0.offset, subtitle: $0.element)) }
    (givenUp, own, gammas, hasClosedReferences) = ([], [], [:], false)
    (list, seen, ordered, questions, whenSettled) = (MpvTracks(), nil, [:], 0, [])
    hasNoPicture = false
    (told, shown, toldDecoders) = (nil, ([], nil), [:])
    // Whatever mpv begins with isn't for it to draw before we know what it is.
    talk.keep("sub-visibility", at: "no")
    for answer in waiting { answer(false) }
  }

  /// mpv has opened it. `done` once what is wanted plays, and the viewer knows the tracks.
  func open(with picks: SkyPicks, then done: @escaping @MainActor () -> Void) {
    talk.ask("track-list") { [self] in
      isOpen = true
      read()
      own = Set(list.all.filter(\.selected).map(\.id))
      ordered = list.playing
      for type in SkyTrackType.allCases {
        let id = picks[type].id(in: list.all)
        chosen[type] = id == SkyTrack.autoId ? nil : id
      }
      second = picks.secondText.flatMap { TrackChoice.find($0, in: list.all)?.id }
      whenSettled.append(done)
      arrange()
    }
  }

  /// At each word of mpv.
  func look() {
    guard isOpen else { return }
    if talk.values["track-list"] != seen, read(), questions == 0 { check() }
    noteGamma()
    tellDecoders()
    showText()
  }

  // MARK: - what the viewer asks for

  func apply(_ settings: SkySettings) {
    assRendering = settings.assRendering
    subtitleDelayMs = settings.subtitleDelayMs
    let isNew = charset != settings.subtitleCharset
    charset = settings.subtitleCharset
    let decodesAnew = decoderMode != settings.options.decoderMode
    decoderMode = settings.options.decoderMode
    guard isOpen else { return }
    if isNew { readAgain() }
    if decodesAnew {
      givenUp.subtract(list.all.filter { $0.type == .video }.map(\.id))
      arrange()
    }
    showText()
  }

  func select(_ type: SkyTrackType, id: String) {
    if type == .text { choices += 1 }
    before[type] = chosen[type]
    chosen[type] = id == SkyTrack.autoId ? nil : id
    // They may want it tried once more.
    givenUp.remove(id)
    arrange()
  }

  func selectSecond(id: String?) {
    second = id == SkyTrack.offId ? nil : id
    if let id { givenUp.remove(id) }
    arrange()
  }

  /// `answer`: yes once mpv has it and the viewer knows of it, no where it can't be had.
  func add(_ subtitle: SkySubtitle, then answer: @escaping @MainActor (Bool) -> Void) {
    guard isOpen else { return tell(.answer(false, answer)) }
    choices += 1
    let index = (files.map(\.listed.index).max() ?? -1) + 1
    files.append(File(listed: .init(index: index, subtitle: subtitle), answer: answer, choices: choices))
    bring(index)
  }

  // MARK: - what is wanted

  private func wanted() -> MpvTracks.Choice {
    // What mpv chose by itself counts as the source's word, and what the viewer chose since doesn't.
    let all = list.all.filter { !givenUp.contains($0.id) }.map { track in
      var track = track
      track.selected = own.contains(track.id)
      return track
    }
    func ours(_ type: SkyTrackType) -> String? {
      chosen[type].flatMap { id in id == SkyTrack.offId || all.contains { $0.id == id } ? id : nil }
    }
    var choice = MpvTracks.Choice()
    choice.picture = ours(.video) ?? best(all.filter { $0.type == .video })
    choice.sound = ours(.audio) ?? TrackChoice.audio(in: all, for: preferences)
    choice.text = ours(.text) ?? TrackChoice.subtitle(in: all, for: preferences, sound: choice.sound)
    // One track can't be both.
    choice.second = all.contains { $0.id == second } && second != choice.text ? second : nil
    return choice
  }

  /// mpv doesn't change the quality by itself, so it gets the best one that may be, and no more than the screen shows.
  /// Those that the device has a decoder for go first: anything else heats it up.
  private func best(_ pictures: [SkyTrack]) -> String? {
    guard list.isLadder else { return (pictures.first(where: \.selected) ?? pictures.first)?.id }
    let easy = pictures.filter { decodes($0.codec ?? "") }
    let rungs = easy.isEmpty ? pictures : easy
    func size(_ rung: SkyTrack) -> (Int, Int) { (rung.height ?? 0, rung.bitrate ?? 0) }
    let enough = ScreenCover.height(of: rungs.compactMap { rung in rung.height.map { (rung.width, $0) } }, for: lines)
    let most = [preferences.maxVideoHeight, enough].compactMap(\.self).min()
    let low = rungs.filter { rung in most.map { rung.height ?? 0 <= $0 } ?? true }
    return (low.max { size($0) < size($1) } ?? rungs.min { size($0) < size($1) })?.id
  }

  /// Sets whatever differs from what is wanted.
  private func arrange() {
    guard isOpen else { return }
    let wanted = wanted()
    for case let id? in [wanted.text, wanted.second] where !list.isInMpv(id) {
      if let index = TrackIds.sideCarId(id) { bring(index) }
    }
    // The sound goes along with the picture that is wanted, also where nobody sees it.
    var numbers = list.numbers(for: wanted)
    // With no sound either, a film would be over at once.
    hasNoPicture = isOutOfSight && wanted.sound != nil && wanted.sound != SkyTrack.offId
    if hasNoPicture { numbers["vid"] = "no" }
    var orders: [Order] = []
    let old = ordered
    // To a track that is the second one mpv says no, and that is easily missed.
    if let first = numbers["sid"], first != "no", first == ordered["secondary-sid"] {
      orders.append(("secondary-sid", "no"))
      ordered["secondary-sid"] = "no"
    }
    for name in ["vid", "aid", "sid", "secondary-sid"] {
      if let number = numbers[name], number != ordered[name] {
        orders.append((name, number))
        ordered[name] = number
      }
    }
    guard !orders.isEmpty else {
      if questions == 0 { settled() }
      return
    }
    let held = orders.contains(where: isReadAgain) ? Held(talk.values) : nil
    for order in withRoom(for: orders, after: old) { set(order) }
    ask(held)
  }

  private typealias Order = (name: String, number: String)

  /// What mpv holds of the film, and where it plays.
  private struct Held {
    /// What begins so close behind the film's place is there soon.
    static let near = 1.0

    let place: Double
    let end: Double
    let ahead: Double
    /// How often its reader has gone to another place.
    let seeks: Double

    init?(_ values: [String: MpvValue]) {
      let cache = values["demuxer-cache-state"]
      guard let place = values["time-pos"]?.number, let end = cache?["cache-end"]?.number,
        let ahead = cache?["cache-duration"]?.number, let seeks = cache?["debug-low-level-seeks"]?.number
      else { return nil }
      (self.place, self.end, self.ahead, self.seeks) = (place, end, ahead, seeks)
    }

    /// Nothing was let go of or read again since `before`. The tracks don't end at the same time, and now others may be
    /// the ones that count.
    func goesOn(from before: Held) -> Bool { end > before.end - Self.near && seeks == before.seeks }
  }

  /// It brings a track that comes in the parts of the film, and mpv has to read them again for it.
  private func isReadAgain(_ order: Order) -> Bool {
    list.isInParts && !isLive && order.number != "no"
      && (Self.delays[order.name] == nil || isOwnText(order.name, order.number))
  }

  /// A subtitle that isn't in a file of its own.
  private func isOwnText(_ name: String, _ number: String?) -> Bool {
    Self.delays[name] != nil && number.flatMap { list.track(list.id(of: $0, in: name)) }.map { !$0.external } ?? false
  }

  private static let delays = ["sid": "sub-delay", "secondary-sid": "secondary-sub-delay"]

  /// For a subtitle mpv goes ten seconds further back, and reads the picture and the sound from there too: over a slow
  /// line the film stands twice as long. That is for a line that has begun by then, and the part that is read has it
  /// anyway. So the subtitle counts as ten seconds early while mpv notes where to begin.
  private func set(_ order: Order) {
    guard let delay = Self.delays[order.name], isReadAgain(order) else { return talk.set(order.name, to: order.number) }
    talk.set(delay, to: MpvOptions.seconds(subtitleDelayMs - 10_000))
    talk.set(order.name, to: order.number)
    talk.set(delay, to: MpvOptions.seconds(subtitleDelayMs))
  }

  /// mpv brings another track in where the film is by reading it from there once more. It doesn't while a subtitle plays
  /// whose lines overlap, as they do where two parts of a film meet. Then the new one begins only where the loaded part
  /// ends, and with a picture the film jumps there: a minute was seen. So the film's own subtitles are off meanwhile.
  private func withRoom(for orders: [Order], after old: [String: String]) -> [Order] {
    let texts = ["sid", "secondary-sid"]
    let bringsPictureOrSound = orders.contains { !texts.contains($0.name) && $0.number != "no" }
    guard orders.contains(where: isReadAgain) else { return orders }
    // One that is changed itself is in nobody's way but a picture's or a sound's.
    let aside = texts.filter { name in
      isOwnText(name, old[name]) && (bringsPictureOrSound || !orders.contains { $0.name == name })
    }
    let rest = orders.filter { !aside.contains($0.name) || $0.number != "no" }
    let back = aside.filter { name in !orders.contains { $0.name == name } }
    return aside.map { ($0, "no") } + rest + back.compactMap { name in old[name].map { (name, $0) } }
  }

  /// `before`: what mpv held before it was told to bring another track. Something else than its subtitles may keep it from
  /// reading the film again, like times that don't rise.
  private func ask(_ before: Held? = nil) {
    questions += 1
    if before != nil { talk.ask("demuxer-cache-state") {} }
    talk.ask("track-list") { [self] in
      questions -= 1
      if read(), questions == 0 { check() }
      if let before, before.ahead > Held.near, Held(talk.values)?.goesOn(from: before) == true {
        tell(.farOff(place: before.place))
      }
    }
  }

  /// False: mpv has let go of the film. What it had stays.
  @discardableResult private func read() -> Bool {
    let now = talk.values["track-list"]
    if now?.list?.isEmpty != false, seen != nil { return false }
    seen = now
    list = MpvTracks(now, gammas: gammas, files: files.filter { $0.answer == nil }.map(\.listed))
    return true
  }

  /// Whether what was set last plays.
  private func check() {
    for (name, number) in ordered where number != "no" && list.playing[name] != number {
      guard let id = list.id(of: number, in: name) else { continue }
      giveUp(id)
    }
    ordered = list.playing
    arrange()
  }

  private func giveUp(_ id: String) {
    givenUp.insert(id)
    for (type, itsId) in chosen where itsId == id { chosen[type] = before.removeValue(forKey: type) }
    if second == id { second = nil }
  }

  /// All that is wanted plays, or is on its way.
  private func settled() {
    let wanted = wanted()
    let isPlayable = !lacks(.video, wanted.picture) && !lacks(.audio, wanted.sound)
    if isPlayable { tellTracks(wanted) } else { tell(.unplayable) }
    let all = whenSettled
    whenSettled = []
    for work in all { work() }
    guard isPlayable else { return }
    tellDecoders()
    showText()
  }

  private func tellTracks(_ wanted: MpvTracks.Choice) {
    var tracks = list.all
    if isOutOfSight {
      for index in tracks.indices where tracks[index].type == .video {
        tracks[index].selected = tracks[index].id == wanted.picture
      }
    }
    // A file shows as chosen as soon as it is.
    if let text = wanted.text, !list.isInMpv(text), TrackIds.sideCarId(text) != nil {
      for index in tracks.indices where tracks[index].type == .text {
        tracks[index].selected = tracks[index].id == text
      }
    }
    guard tracks != told else { return }
    told = tracks
    tell(.tracks(tracks))
  }

  private func lacks(_ type: SkyTrackType, _ choice: String?) -> Bool {
    choice == nil && list.all.contains { $0.type == type }
  }

  // MARK: - files beside the film

  private func place(_ index: Int) -> Int? { files.firstIndex { $0.listed.index == index } }

  private func bring(_ index: Int) {
    guard let place = place(index), files[place].stand == .apart else { return }
    files[place].stand = .coming
    files[place].charset = charset
    let (mine, charset) = (film, charset)
    var isLate = false
    let isWanted: @MainActor @Sendable () -> Bool = { [weak self] in
      guard let self, mine == film else { return false }
      return self.isWanted(index)
    }
    store.file(for: files[place].listed.subtitle, charset: charset, isWanted: isWanted) { [weak self] url in
      guard let self, mine == film else { return }
      if charset != self.charset { again(index) } else if let url { give(index, url) } else { isLost(index) }
      if isLate { hasToldLate() }
    }
    isLate = true
  }

  /// Not once the viewer has chosen something else.
  private func isWanted(_ index: Int) -> Bool {
    guard let place = place(index) else { return false }
    if files[place].answer != nil { return files[place].choices == choices }
    let (wanted, id) = (wanted(), files[place].listed.id)
    return wanted.text == id || wanted.second == id
  }

  private func again(_ index: Int) {
    if let place = place(index) { files[place].stand = .apart }
    bring(index)
  }

  private func give(_ index: Int, _ url: URL) {
    guard let place = place(index) else { return }
    // What passed for a subtitle may be a list after all, and then it leads nowhere. The film has its own by now.
    if !hasClosedReferences { talk.set("file-local-options/access-references", to: "no") }
    hasClosedReferences = true
    let subtitle = files[place].listed.subtitle
    talk.send(["sub-add", url.path, "auto", subtitle.label ?? "", subtitle.language ?? ""]) { [self] error, _ in
      guard error == nil, let place = self.place(index) else { return isLost(index) }
      guard files[place].charset == charset else { return takeOut(index, url) }
      files[place].listed.url = url
      files[place].stand = .inMpv
      let answer = files[place].answer
      files[place].answer = nil
      if let answer {
        // Whoever brings a file wants to read it, unless they have chosen something else since.
        if files[place].choices == choices { chosen[.text] = files[place].listed.id }
        whenSettled.append { [self] in tell(.answer(true, answer)) }
      }
      ask()
    }
  }

  /// While mpv read it, another encoding was chosen. Which number it has there says only the next list.
  private func takeOut(_ index: Int, _ url: URL) {
    talk.ask("track-list") { [self] in
      guard let place = place(index) else { return }
      var file = files[place].listed
      file.url = url
      let list = MpvTracks(talk.values["track-list"], files: [file])
      if let sid = list.numbers(for: .init(text: file.id))["sid"], sid != "no" { talk.send(["sub-remove", sid]) }
      again(index)
    }
  }

  private func isLost(_ index: Int) {
    guard let place = place(index) else { return }
    files[place].stand = .apart
    if let answer = files[place].answer {
      files.remove(at: place)
      return tell(.answer(false, answer))
    }
    giveUp(files[place].listed.id)
    arrange()
  }

  /// With another encoding, those that mpv has are read once more, each when it is wanted.
  private func readAgain() {
    givenUp = givenUp.filter { TrackIds.sideCarId($0) == nil }
    for place in files.indices where files[place].stand == .inMpv {
      let id = files[place].listed.id
      if let sid = list.numbers(for: .init(text: id))["sid"], sid != "no" { talk.send(["sub-remove", sid]) }
      files[place].listed.url = nil
      files[place].stand = .apart
    }
    ask()
  }

  // MARK: - what shows

  /// mpv draws what only it can. All other text goes to the app, line by line.
  private func showText() {
    let first = list.all.first { $0.type == .text && $0.selected }
    let isDrawn = first.map { $0.isPictures || Self.isStyled($0) && assRendering == .fileStyle } ?? false
    talk.keep("sub-visibility", at: isDrawn ? "yes" : "no")
    let now = (
      first: first == nil || isDrawn ? [] : lines("sub-text/ass"),
      second: list.second.map { $0.isPictures ? [] : lines("secondary-sub-text/ass") }
    )
    guard now.first != shown.first || now.second != shown.second else { return }
    shown = now
    tell(.cues(Self.cues(now.first), second: now.second.map(Self.cues)))
  }

  private func lines(_ property: String) -> [CueText] { AssText.events(talk.values[property]?.text ?? "") }

  /// mpv says which lines show now. When they came and when they go is its own business.
  private static func cues(_ lines: [CueText]) -> [SkyCue] {
    lines.enumerated().map { place, line in
      SkyCue(id: place, start: 0, end: .infinity, spans: line.spans, placement: line.placement)
    }
  }

  private static func isStyled(_ track: SkyTrack) -> Bool { ["ass", "ssa"].contains(track.codec ?? "") }

  private func tellDecoders() {
    let hardware = talk.values["hwdec-current"]?.text
    for type in [SkyTrackType.video, .audio] {
      guard let name = list.decoders[type], type == .audio || hardware != nil else { continue }
      let isHardware = type == .video && hardware != "no"
      let word = "\(name) \(isHardware)"
      guard word != toldDecoders[type] else { continue }
      toldDecoders[type] = word
      tell(.decoder(name, type, isHardware: isHardware))
    }
  }

  /// Whether a picture is HDR shows only once it plays.
  private func noteGamma() {
    guard questions == 0, let gamma = talk.values["video-params/gamma"]?.text, let picture = Int(ordered["vid"] ?? ""),
      gammas[picture] != gamma
    else { return }
    gammas[picture] = gamma
    read()
    settled()
  }
}
