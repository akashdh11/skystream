import Foundation

/// The kinds of subtitle files that both engines read. The raw value is the ending by which they know one.
///
/// What a file is shows in how it begins: many have a wrong name or none. mpv and FFmpeg would also take a list of other
/// files for one, and open whatever that names. They too go by the beginning, so what doesn't begin as a subtitle does
/// isn't handed on, whatever comes further down.
public enum SubtitleFormat: String, CaseIterable, Sendable {
  case srt, vtt, ass
  /// SAMI.
  case smi
  /// MicroDVD, which counts in pictures.
  case sub
  /// The pictures of a Blu-ray.
  case sup

  /// `data` is in UTF-8, unless it holds pictures.
  static func of(_ data: Data) -> SubtitleFormat? {
    if isPictures(data) { return .sup }
    let text = String(decoding: data.prefix(64 * 1024), as: UTF8.self).drop { $0.isWhitespace || $0 == "\u{FEFF}" }
    if text.hasPrefix("WEBVTT") { return .vtt }
    if text.prefix(5).lowercased() == "<sami" { return .smi }
    if text.starts(with: #/\{(\d+|DEFAULT)\}\{\d*\}/#) { return .sub }
    // A comment, one of its sections, or a line of it right away.
    if text.starts(with: #/;|\[(Script Info|V4\+? Styles|Events)\]|Dialogue:/#.ignoresCase()) {
      return text.contains(#/(^|\n|\r)Dialogue:/#) || text.hasPrefix("[Script Info]") ? .ass : nil
    }
    // The number of its first line, or the times right away.
    let times = #/\d:\d{1,2}[,.]\d{1,3}[ \t]*-->[ \t]*\d/#
    return text.first?.isNumber == true && text.contains(times) ? .srt : nil
  }

  /// A mark, two times of four bytes each, and one of five kinds of segments.
  fileprivate static func isPictures(_ data: Data) -> Bool {
    let head = [UInt8](data.prefix(11))
    return head.count == 11 && head.starts(with: [0x50, 0x47]) && [0x14, 0x15, 0x16, 0x17, 0x80].contains(head[10])
  }
}

/// The subtitle files beside a film, as files on this device that an engine reads: each fetched when it is first
/// chosen, and all text in UTF-8.
///
/// Each engine has one of its own, with a folder that nobody else uses.
@MainActor
public final class SubtitleStore {
  public typealias Get = @Sendable (_ url: URL, _ headers: [String: String]) async -> SkyFetcher.Outcome

  private struct Key: Hashable {
    let url: URL
    let headers: [String: String]
  }

  private let parent: URL
  private let get: Get
  private let waits: [Double]
  private let patience: Double
  /// This film's. The next one gets another, so what still comes for this one can't turn up there.
  private var folder: URL?
  /// Keeps `FilmFolders` from taking that folder away.
  private var hold: FileHandle?
  /// The files as they came.
  private var fetches: [Key: Task<URL?, Never>] = [:]
  private var number = 0

  /// Whatever an app that ended early has left in `parent` goes.
  ///
  /// A server in trouble is asked again, and one whose connection broke, after each of the `waits`. No try begins once the
  /// first lies `patience` back: whoever has chosen the subtitle has waited long enough by then. All in seconds.
  public init(
    in parent: URL, waits: [Double] = [1, 3], patience: Double = 10, get: @escaping Get = SubtitleStore.fetch
  ) {
    (self.parent, self.get, self.waits, self.patience) = (parent, get, waits, patience)
    try? FileManager.default.removeItem(at: parent)
  }

  public nonisolated static let limit = 10 * 1024 * 1024

  @Sendable public nonisolated static func fetch(_ url: URL, _ headers: [String: String]) async -> SkyFetcher.Outcome {
    await SkyFetcher.get(url, headers: headers, seconds: 10, bytes: limit)
  }

  private nonisolated static func asksAgain(
    _ get: @escaping Get, after waits: [Double], within patience: Double,
    while isWanted: @escaping @MainActor @Sendable () -> Bool
  ) -> Get {
    { url, headers in
      let clock = ContinuousClock()
      let latest = clock.now + .seconds(patience)
      var outcome = await get(url, headers)
      for wait in waits {
        guard case .failed(let finding) = outcome, finding.cause == .connection, clock.now + .seconds(wait) < latest,
          (try? await Task.sleep(for: .seconds(wait))) != nil, await isWanted()
        else { break }
        outcome = await get(url, headers)
      }
      return outcome
    }
  }

  /// `charset` is what the viewer has set; it goes before what the source says. Another one makes a new file out of what
  /// was fetched. Nil comes back where it can't be had or read, or after a `clear`. Once it isn't wanted any more, no
  /// server is asked again.
  public func file(
    for subtitle: SkySubtitle, charset: String?, isWanted: @escaping @MainActor @Sendable () -> Bool,
    then answer: @escaping @MainActor (URL?) -> Void
  ) {
    guard let folder = folder ?? begin() else { return answer(nil) }
    number += 1
    let name = folder.appending(path: "\(number)")
    let charset = charset ?? subtitle.charset
    let key = Key(url: subtitle.url, headers: RequestHeaders.fields(for: subtitle))
    let fetch =
      fetches[key]
      ?? Task.detached { [get = Self.asksAgain(get, after: waits, within: patience, while: isWanted)] in
        await Self.keep(key.url, key.headers, as: name.appendingPathExtension("raw"), get)
      }
    fetches[key] = fetch
    Task {
      let kept = await fetch.value
      let file = await Task.detached { kept.flatMap { Self.convert($0, charset, to: name) } }.value
      guard self.folder == folder else { return answer(nil) }
      // Whoever chooses it once more has the server asked once more: it may have said something else in its place.
      if file == nil, fetches[key] == fetch { fetches[key] = nil }
      answer(file)
    }
  }

  /// The film is over: nothing of its files stays.
  public func clear() {
    for fetch in fetches.values { fetch.cancel() }
    fetches = [:]
    if let folder { try? FileManager.default.removeItem(at: folder) }
    folder = nil
    hold = nil
  }

  private func begin() -> URL? {
    let new = parent.appending(path: UUID().uuidString)
    guard (try? FileManager.default.createDirectory(at: new, withIntermediateDirectories: true)) != nil else {
      return nil
    }
    folder = new
    hold = FilmFolders.hold(new)
    return new
  }

  private nonisolated static func keep(
    _ url: URL, _ headers: [String: String], as file: URL, _ get: Get
  ) async -> URL? {
    if url.isFileURL { return url }
    guard case .answer(let answer) = await get(url, headers), answer.isWhole, !Task.isCancelled else { return nil }
    return write(answer.data, to: file)
  }

  private nonisolated static func convert(_ kept: URL, _ charset: String?, to name: URL) -> URL? {
    guard let size = try? kept.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= limit,
      let data = try? Data(contentsOf: kept)
    else { return nil }
    let readable = SubtitleFormat.isPictures(data) ? data : SubtitleCharset.utf8(data, charset: charset)
    guard let readable, let format = SubtitleFormat.of(readable) else { return nil }
    return write(readable, to: name.appendingPathExtension(format.rawValue))
  }

  private nonisolated static func write(_ data: Data, to file: URL) -> URL? {
    (try? data.write(to: file)).map { file }
  }
}
