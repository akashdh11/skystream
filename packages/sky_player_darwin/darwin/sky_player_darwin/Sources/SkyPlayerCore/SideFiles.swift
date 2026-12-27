import Foundation

/// How an engine takes a subtitle file that lies on this device.
@MainActor
public protocol SideFileReader: AnyObject {
  /// Reads it. Where `shows` still says so by then, it shows it in the same step, and nothing in between.
  func read(
    _ file: URL, _ subtitle: SkySubtitle, asSecond: Bool, shows: @escaping @MainActor () -> Bool,
    then answer: @escaping @MainActor (SideFiles.Reading) -> Void)
  /// One that it has read. `number` is its own for it.
  func show(_ number: Int, asSecond: Bool)
  func forget(_ number: Int)
}

/// The subtitle files beside a film, for AetherEngine: each is fetched, read and shown when it is chosen. The choice
/// itself is made elsewhere, among all the subtitles of the film.
@MainActor
public final class SideFiles {
  public enum Reading: Equatable, Sendable {
    case isShown(Int)
    /// Something else was chosen meanwhile.
    case isRead(Int)
    case failed
  }

  private struct File {
    enum Stand: Equatable {
      case apart, coming
      case there(Int)
    }

    let index: Int
    let subtitle: SkySubtitle
    var stand = Stand.apart
    /// For one that `add` brings. It isn't listed before the engine has read it.
    var answer: (@MainActor (Bool) -> Void)?
    /// How often a subtitle had been chosen by then.
    var choices = 0

    var id: String { TrackIds.sideCar(index) }
  }

  /// The list is another one, or it can be chosen among other files. `chosen`: a file that has just come, for whoever
  /// brought it wants to read it.
  public var onChange: @MainActor (_ chosen: String?) -> Void = { _ in }

  private let store: any SubtitleFetching
  private weak var reader: (any SideFileReader)?
  private var film = 0
  private var source: URL?
  private var files: [File] = []
  private var isOpen = false
  private var charset: String?
  private var choices = 0
  /// Which file is to show, and which does, in the first place and in the second.
  private var wanted: [Bool: Int] = [:]
  private var shown: [Bool: Int] = [:]
  /// They couldn't be had, or the engine couldn't read them.
  private var givenUp: Set<Int> = []

  public init(store: any SubtitleFetching, reader: any SideFileReader) {
    self.store = store
    self.reader = reader
  }

  // MARK: - the film comes and goes

  /// Another film, or none. One that is loaded once more finds its files again, without asking for them anew.
  public func begin(_ load: SkyLoad?) {
    film += 1
    let waiting = files.compactMap(\.answer)
    if load == nil || load?.request.source.url != source { store.clear() }
    source = load?.request.source.url
    let subtitles = (load?.request.source.subtitles ?? []) + (load?.picks.added ?? [])
    files = subtitles.enumerated().map { File(index: $0.offset, subtitle: $0.element) }
    (isOpen, choices, wanted, shown, givenUp) = (false, 0, [:], [:], [])
    for answer in waiting { answer(false) }
  }

  /// The engine can read files from now on.
  public func open() {
    isOpen = true
    for file in files where file.answer != nil && file.stand == .apart { bring(file.index, asSecond: false) }
    settle()
  }

  /// The engine opens the same film from nothing, and has none of them any more. What was chosen stays chosen, and `open`
  /// comes again.
  public func areForgotten() {
    film += 1
    for place in files.indices { files[place].stand = .apart }
    (isOpen, shown) = (false, [:])
  }

  // MARK: - the list

  /// In their order. `selected`: it shows, or is on its way.
  public var tracks: [SkyTrack] {
    files.filter { $0.answer == nil }.map { file in
      let title = TrackTitle.named(file.subtitle.label)
      let language = TrackTitle.language(file.subtitle.language)
      return SkyTrack(
        type: .text, id: file.id,
        label: TrackLabel.text(title: title, language: language, place: file.index + 1), language: language,
        forced: title.map(TrackTitle.isForced) == true,
        commentary: title.map(TrackTitle.isCommentary) == true, external: true, selected: wanted[false] == file.index)
    }
  }

  /// Those that nobody should choose by themselves.
  public var lost: Set<String> { Set(givenUp.map(TrackIds.sideCar)) }

  // MARK: - what is wanted

  /// The viewer has chosen a subtitle, whichever. They may want a file tried once more.
  public func isChosen(_ id: String, asSecond: Bool) {
    if !asSecond { choices += 1 }
    if let index = TrackIds.sideCarId(id) { givenUp.remove(index) }
  }

  /// `id`: what is to show in that place. It does nothing for what is no file, but to forget the file before it.
  public func want(_ id: String?, asSecond: Bool) {
    let index = id.flatMap(TrackIds.sideCarId).flatMap { index in place(index).map { _ in index } }
    if index == nil { shown[asSecond] = nil }
    wanted[asSecond] = index
    settle()
  }

  /// `answer`: yes once the engine has it and it is in the list, no where it can't be had.
  public func add(_ subtitle: SkySubtitle, then answer: @escaping @MainActor (Bool) -> Void) {
    guard isOpen else { return answer(false) }
    choices += 1
    let index = (files.map(\.index).max() ?? -1) + 1
    files.append(File(index: index, subtitle: subtitle, answer: answer, choices: choices))
    bring(index, asSecond: false)
  }

  /// With another encoding they are read once more, each when it is wanted.
  public func apply(charset: String?) {
    guard charset != self.charset else { return }
    self.charset = charset
    givenUp = []
    for place in files.indices {
      if case .there(let number) = files[place].stand {
        files[place].stand = .apart
        reader?.forget(number)
      }
    }
    shown = [:]
    settle()
  }

  // MARK: - one after the other

  private func place(_ index: Int) -> Int? { files.firstIndex { $0.index == index } }

  private func settle() {
    guard isOpen else { return }
    for isSecond in [false, true] {
      guard let index = wanted[isSecond], shown[isSecond] != index, !givenUp.contains(index), let place = place(index)
      else { continue }
      switch files[place].stand {
      case .coming: break
      case .apart: bring(index, asSecond: isSecond)
      case .there(let number):
        shown[isSecond] = index
        reader?.show(number, asSecond: isSecond)
      }
    }
  }

  private func bring(_ index: Int, asSecond isSecond: Bool) {
    guard let place = place(index), files[place].stand == .apart else { return }
    files[place].stand = .coming
    let (mine, charset, subtitle) = (film, charset, files[place].subtitle)
    let isWanted: @MainActor @Sendable () -> Bool = { [weak self] in
      guard let self, mine == film else { return false }
      return self.isWanted(index)
    }
    store.file(for: subtitle, charset: charset, isWanted: isWanted) { [weak self] url in
      guard let self, mine == film else { return }
      guard charset == self.charset else { return again(index, asSecond: isSecond) }
      guard let url, let reader else { return isLost(index) }
      let shows: @MainActor () -> Bool = { [weak self] in
        guard let self, mine == film, charset == self.charset, let place = self.place(index) else { return false }
        return files[place].answer == nil ? wanted[isSecond] == index : files[place].choices == choices
      }
      reader.read(url, subtitle, asSecond: isSecond, shows: shows) { [weak self] reading in
        guard let self, mine == film else { return }
        take(reading, index, asSecond: isSecond, with: charset)
      }
    }
  }

  /// Not once the viewer has chosen something else.
  private func isWanted(_ index: Int) -> Bool {
    guard let place = place(index) else { return false }
    return files[place].answer == nil ? wanted.values.contains(index) : files[place].choices == choices
  }

  private func again(_ index: Int, asSecond isSecond: Bool) {
    guard let place = place(index) else { return }
    files[place].stand = .apart
    if files[place].answer != nil { bring(index, asSecond: isSecond) } else { settle() }
  }

  private func take(_ reading: Reading, _ index: Int, asSecond isSecond: Bool, with charset: String?) {
    guard let place = place(index) else { return }
    let number: Int
    switch reading {
    case .failed: return charset == self.charset ? isLost(index) : again(index, asSecond: isSecond)
    case .isShown(let its), .isRead(let its): number = its
    }
    guard charset == self.charset else {
      reader?.forget(number)
      return again(index, asSecond: isSecond)
    }
    files[place].stand = .there(number)
    if case .isShown = reading { (shown[isSecond], wanted[isSecond]) = (index, index) }
    let answer = files[place].answer
    files[place].answer = nil
    // Whoever brings a file wants to read it, unless they have chosen something else since.
    let isChosen = answer != nil && files[place].choices == choices
    onChange(isChosen ? files[place].id : nil)
    answer?(true)
    settle()
  }

  private func isLost(_ index: Int) {
    guard let place = place(index) else { return }
    if let answer = files[place].answer {
      files.remove(at: place)
      return answer(false)
    }
    files[place].stand = .apart
    givenUp.insert(index)
    for (isSecond, its) in wanted where its == index { wanted[isSecond] = nil }
    onChange(nil)
  }
}
