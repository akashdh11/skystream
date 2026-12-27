import Foundation

/// Which films AetherEngine asks for once, and pulls for as long as there is room (`heldSourceConnection`), and which
/// anew every 32 MB.
///
/// Many servers begin each answer slowly, and some refuse a line that asks often. So it is once wherever that works. Such
/// a request goes by HTTP/1.1, past the system's proxy, and without the name and password in an address. Where that
/// won't do, the film goes through `FilmRelay`.
public struct OneRequest: Sendable {
  /// How a server took such a request.
  public enum Answer: Sendable, Equatable {
    /// It sends the film, from the byte that was asked for.
    case taken
    /// It sent the whole film, whatever was asked for: it knows no parts. Asked for 32 MB it shows that at once, and to a
    /// request without an end only with the first jump, where it is too late.
    case wholeFilm
    /// Nothing came for `patience`.
    case nothing
    /// An error that may be for the way of asking.
    case refused
  }

  /// How a film is asked for.
  public struct Way: Sendable, Equatable {
    /// With one request, else anew every 32 MB.
    public var isOnce = false
    /// Through `FilmRelay`, else by the engine's own reader.
    public var isRelayed = false

    public init(isOnce: Bool = false, isRelayed: Bool = false) {
      (self.isOnce, self.isRelayed) = (isOnce, isRelayed)
    }
  }

  /// So long, in seconds, a server may be silent. Asked the other way it gets the engine's whole patience. Some answer
  /// each request after 8 s, and that answer must not be thrown away as it comes.
  public static let patience = 9.0
  /// And so long, from the same moment on, where the film's end has come meanwhile. Such a server isn't slow with
  /// everything: it may have no answer to a request without an end.
  public static let patienceWithTheEnd = 8.0
  /// A server is asked for a film at once again after so many seconds: it may only have been away for a moment.
  private static let memory = 600.0

  /// The servers that don't take it, and until when that counts. On this device it is the films.
  private var fails: [String: Double] = [:]
  /// The servers whose lines fall silent, and until when that counts.
  private var silent: [String: Double] = [:]
  private static let memoryOfSilence = 3600.0
  /// The servers that said no to such a request, and sent the film the usual way: with HTTP/2, which such a request
  /// doesn't speak, or because it was for less.
  private var refusing: Set<String> = []
  private var speaksMore: Set<String> = []
  /// Those that say no to it with HTTP/2 as well.
  private var refusesAny: Set<String> = []
  /// The servers that have taken it.
  private var fits: Set<String> = []
  /// Those that send what they are asked for: see `MadeUpRanges`.
  private var honest: Set<String> = []
  /// Addresses that were given for a film's and lead to a playlist.
  private var playlists: Set<URL> = []

  /// The refusal of an unusual request looks like that of a dead link.
  private static let refusals: Set<Int> = [400, 403, 405, 406, 426, 501, 505]

  public init() {}

  /// `hasProxy`: the system sends through a proxy what goes to others. `isBegun`: its first bytes are there already. Then
  /// nobody hears what the server says to the request behind them, so it is one that has taken such a request before. Of
  /// the app's own server only the film is known, and it is trusted until `beginsAnew`. The relay fetches them itself.
  public func way(for source: SkySource, hasProxy: Bool, isBegun: Bool = false, now: Double) -> Way {
    guard source.kind == .remote, source.format == .progressive, source.isLiveHint != true, source.url.user == nil,
      let server = Self.server(of: source.url)
    else { return Way() }
    let isRefused = fails[server].map { $0 >= now } == true
    if Self.isThisDevice(source.url) { return Way(isOnce: !isRefused) }
    // The relay leads to one address, and a playlist's names to others.
    if playlists.contains(source.url) { return Way() }
    if silent[server].map({ $0 >= now }) == true { return Way(isOnce: !isRefused, isRelayed: true) }
    if isRefused ? speaksMore.contains(server) : hasProxy { return Way(isOnce: true, isRelayed: true) }
    return Way(isOnce: !isRefused && (!isBegun || fits.contains(server)))
  }

  /// Whether `FilmRelay` could ask for it. What the app's own server sends it could only ask of that one.
  public static func canBeRelayed(_ source: SkySource) -> Bool {
    source.kind == .remote && source.format == .progressive && source.isLiveHint != true && source.url.user == nil
      && server(of: source.url) != nil && !isThisDevice(source.url)
  }

  /// Its line has fallen silent under a film that waited, and it is there all the same.
  public mutating func isSilent(_ url: URL, now: Double) {
    if let server = Self.server(of: url) { silent[server] = now + Self.memoryOfSilence }
  }

  /// What it sends as a film is a playlist. `FilmRelay` has seen that.
  public mutating func isPlaylist(_ url: URL) { playlists.insert(url) }

  /// It has sent the film in parts.
  public mutating func takesParts(_ url: URL) {
    guard url.scheme?.lowercased() == "https", let server = Self.server(of: url), refusing.contains(server),
      !refusesAny.contains(server)
    else { return }
    speaksMore.insert(server)
  }

  public mutating func isFit(for url: URL) {
    if let server = Self.server(of: url) { fits.insert(server) }
  }

  /// A film that was asked for once behind its first bytes is opened again in its middle, after so many `bytes` without
  /// those first ones. Where hardly any have come, the way of asking may be the reason.
  public mutating func beginsAnew(_ url: URL, after bytes: Int64, now: Double) {
    if bytes < Self.proof { isUnfit(for: url, now: now) }
  }

  /// More than the engine reads of a file's end by requests of their own.
  public static let proof: Int64 = 1 << 20

  /// `MadeUpRanges` has asked it.
  public mutating func isHonest(_ url: URL) {
    if let server = Self.server(of: url) { honest.insert(server) }
  }

  public func isKnownToBeHonest(_ url: URL) -> Bool { Self.server(of: url).map(honest.contains) == true }

  /// It took the request badly, or not at all. `isRefusal`: it said no, or ended the handshake.
  public mutating func isUnfit(for url: URL, isRefusal: Bool = false, isRelayed: Bool = false, now: Double) {
    guard let server = Self.server(of: url) else { return }
    fails[server] = now + Self.memory
    fits.remove(server)
    speaksMore.remove(server)
    if isRelayed { refusesAny.insert(server) }
    if isRefusal { refusing.insert(server) } else { refusing.remove(server) }
  }

  /// A film didn't open, `seconds` after it was asked for. True: it is worth another try right away, the other way.
  ///
  /// Where the other way fails as well, it wasn't the way.
  public mutating func failed(
    on url: URL, _ way: Way, _ finding: FailureMapper.Finding, after seconds: Double, now: Double
  ) -> Bool {
    guard let server = Self.server(of: url) else { return false }
    if way.isRelayed, playlists.contains(url) { return true }
    // The relay can't say why it reaches nobody. The engine's own reader can.
    let wasSilent = way.isRelayed && silent.removeValue(forKey: server) != nil
    guard way.isOnce else {
      fails[server] = nil
      return wasSilent
    }
    guard Self.mayBeTheWay(finding) else { return wasSilent }
    isUnfit(for: url, isRefusal: true, isRelayed: way.isRelayed, now: now)
    return seconds < Self.patience + 1
  }

  /// `line`: one of AetherEngine's log, about the first bytes of a film. Nil: it says nothing of the kind.
  public static func answer(in line: String) -> Answer? {
    guard line.hasPrefix("[SourceOpen] "), line.contains(" phase=first-data ") else { return nil }
    if line.contains(" result=timeout ") { return .nothing }
    if line.contains(" result=data ") { return line.contains(" status=200 ") ? .wholeFilm : .taken }
    return line.contains(" result=ended ") && refusals.contains { line.contains(" status=\($0) ") } ? .refused : nil
  }

  /// `line`: one of the same log. The film's last bytes have come from the server.
  public static func isTheEnd(in line: String) -> Bool {
    line.hasPrefix("[AVIOReader] ") && line.contains(" tail prefetch installed ") && line.contains(" after ")
      && !line.contains(" seekhead ")
  }

  /// `line`: one of the same log. The server has said something to the request for the first bytes, if only that it is
  /// busy.
  public static func isAWord(in line: String) -> Bool {
    line.hasPrefix("[SourceOpen] ") && line.contains(" result=") && !line.contains(" result=cancelled ")
  }

  /// How large the film is, by the same line.
  public static func size(in line: String) -> Int64? {
    guard let place = line.range(of: " size=") else { return nil }
    return Int64(line[place.upperBound...].prefix { $0 != " " }).flatMap { $0 > 0 ? $0 : nil }
  }

  /// Not where the server has said what is wrong with the film.
  private static func mayBeTheWay(_ finding: FailureMapper.Finding) -> Bool {
    guard let status = finding.failure.httpStatus else {
      return finding.cause == .connection || FailureMapper.isAboutTheHandshake(finding)
    }
    return refusals.contains(status)
  }

  private static func server(of url: URL) -> String? {
    guard let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme), let host = url.host?.lowercased()
    else { return nil }
    // The app's own server hands on what many others send: there it is about the film.
    if isThisDevice(url) { return url.absoluteString }
    return "\(scheme)://\(host):\(url.port ?? (scheme == "https" ? 443 : 80))"
  }

  /// The app's own server hands on what others send, and no proxy lies before it.
  private static func isThisDevice(_ url: URL) -> Bool {
    ["127.0.0.1", "::1", "localhost"].contains(url.host?.lowercased())
  }
}
