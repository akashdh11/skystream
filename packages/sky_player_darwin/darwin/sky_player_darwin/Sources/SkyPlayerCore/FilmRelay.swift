import Darwin
import Foundation

/// A small server on this device, between AetherEngine and the server of one film.
///
/// The engine's own reader waits 20 s on a line that has fallen silent, and where it asks for a film once it speaks
/// HTTP/1.1 past the system's proxy. The relay asks with `URLSession`, which speaks HTTP/2 and minds the proxy, and it
/// drops a silent line after `patience`. Every request of the engine's is one request to the server, with its headers,
/// and what the server says goes back as it is: so the engine still sees each refusal, each size and each false range.
/// Only a playlist it keeps to itself.
///
/// It keeps nothing of the film. What the engine doesn't take stays with the server: the session's queue waits in the
/// `send`, and then `URLSession` reads no further.
public final class FilmRelay: @unchecked Sendable {
  /// So long, in seconds, a line may be silent while the engine waits for more.
  public static let patience = 4.0
  /// The same at a server where a line has fallen silent and another one went on.
  private static let patienceOnceKnown = 1.5

  /// So long, in seconds, a server may still count a line of ours that is over. Many take one at a time.
  private static let counted = 3.0
  /// With a 403 most say that the link has run out, and the app should soon hear of that. So only where a line has
  /// fallen silent.
  private static let countedByA403 = 1.5
  /// Behind a redirect it may have had enough of us for good, and the film's own address may lead to another one.
  private static let countedElsewhere = 1.2
  /// The first pause before it is asked once more, in seconds. Each one is longer than the last.
  private static let pause = 0.4
  /// So it says that it doesn't want us, or not so much of us.
  static let turnsAway: Set<Int> = [403, 429, 503, 509]

  /// What the engine opens. Nobody else on this device can guess it, and it leads to this film alone.
  public let address: URL

  fileprivate let origin: Origin
  fileprivate let film: URL
  /// What a line gets that was asked for anew: it may need longer for its first byte.
  fileprivate let longPatience: Double
  /// A line had fallen silent, and the server has gone on on another one.
  fileprivate let onSilence: @Sendable () -> Void
  /// It is a playlist, and nobody gets it here: its names lead to places beside it.
  fileprivate let onPlaylist: @Sendable () -> Void
  private let first: Double
  private let path: String
  private let port: UInt16

  private let lock = NSLock()
  private var listener: Int32
  private var isOver = false
  private var passages: [ObjectIdentifier: Passage] = [:]
  private var place: Place?
  /// The requests that were dropped and are not gone yet. Some servers take one at a time.
  fileprivate let leaving = DispatchGroup()
  /// When a line was dropped last, in seconds of the system's clock.
  private var droppedAt: Double?
  /// It had brought nothing for long.
  private var wasSilent = false
  private var fallsSilent = false

  /// `isAfterOne`: a line to that server has fallen silent, and has just been dropped for this. Nil for an address that
  /// isn't on the web, and where the system gives no port.
  public init?(
    to film: URL, patience: Double = FilmRelay.patience, isAfterOne: Bool = false,
    onSilence: @escaping @Sendable () -> Void, onPlaylist: @escaping @Sendable () -> Void
  ) {
    guard let origin = Origin(film), let (listener, port) = Self.listen(on: 0) else { return nil }
    (self.origin, self.film, first, longPatience) = (origin, film, patience, patience * 2)
    (self.onSilence, self.onPlaylist) = (onSilence, onPlaylist)
    (self.listener, self.port) = (listener, port)
    if isAfterOne { (droppedAt, fallsSilent) = (Self.now, true) }
    // The engine may go by the name's end.
    let kind = film.pathExtension.filter { $0.isASCII && ($0.isLetter || $0.isNumber) }.prefix(5)
    path = "/\(UUID().uuidString.lowercased())/film" + (kind.isEmpty ? "" : ".\(kind)")
    address = URL(string: "http://127.0.0.1:\(port)\(path)")!
    let thread = Thread { [weak self] in Self.accept { self } }
    thread.name = "FilmRelay"
    thread.start()
  }

  deinit { close(listener) }

  /// Whoever reads from it now is cut off.
  public func stop() {
    let all = lock.withLock {
      isOver = true
      defer { passages = [:] }
      return Array(passages.values)
    }
    for passage in all { passage.end() }
  }

  #if DEBUG
    /// As iOS does to an app that it suspends.
    func losesItsSocket() { lock.withLock { _ = close(listener) } }
  #endif

  // MARK: the listener

  private static func listen(on port: UInt16) -> (Int32, UInt16)? {
    let socket = Darwin.socket(AF_INET, SOCK_STREAM, 0)
    guard socket >= 0 else { return nil }
    var yes: Int32 = 1
    setsockopt(socket, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))
    var address = sockaddr_in()
    address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
    address.sin_family = sa_family_t(AF_INET)
    address.sin_port = port.bigEndian
    address.sin_addr.s_addr = inet_addr("127.0.0.1")
    let isBound = withUnsafePointer(to: &address) {
      $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
        Darwin.bind(socket, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) == 0
      }
    }
    guard isBound, Darwin.listen(socket, 16) == 0, let port = Self.port(of: socket) else {
      close(socket)
      return nil
    }
    return (socket, port)
  }

  /// Nil: the system has taken the socket back.
  private static func port(of socket: Int32) -> UInt16? {
    var address = sockaddr_in()
    var size = socklen_t(MemoryLayout<sockaddr_in>.size)
    let isThere = withUnsafeMutablePointer(to: &address) {
      $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(socket, $0, &size) == 0 }
    }
    return isThere && address.sin_port != 0 ? UInt16(bigEndian: address.sin_port) : nil
  }

  /// Holds the relay only for a moment at a time, so that it can go.
  private static func accept(_ relay: () -> FilmRelay?) {
    while let socket = relay()?.current {
      var look = pollfd(fd: socket, events: Int16(POLLIN), revents: 0)
      let count = poll(&look, 1, 1000)
      guard let relay = relay(), relay.current != nil else { return }
      if count > 0, look.revents & Int16(POLLIN) != 0 {
        let caller = Darwin.accept(socket, nil, nil)
        if caller >= 0 {
          relay.serve(caller)
          continue
        }
      }
      // iOS takes the sockets of an app that it suspends. The engine knows this port alone.
      if port(of: socket) != relay.port { relay.listensAnew() } else if count != 0 { usleep(10_000) }
    }
  }

  private var current: Int32? { lock.withLock { isOver ? nil : listener } }

  private func listensAnew() {
    lock.withLock {
      close(listener)
      listener = -1
    }
    while current != nil {
      if let (socket, _) = Self.listen(on: port) { return lock.withLock { listener = socket } }
      usleep(100_000)
    }
  }

  // MARK: one request

  fileprivate static var now: Double { ProcessInfo.processInfo.systemUptime }

  fileprivate func hasDroppedALine(isSilent: Bool) { lock.withLock { (droppedAt, wasSilent) = (Self.now, isSilent) } }

  /// So long a line may be silent now.
  fileprivate var patience: Double {
    lock.withLock { fallsSilent } ? min(first, Self.patienceOnceKnown) : first
  }

  fileprivate func hasSeenALineDie() {
    lock.withLock { fallsSilent = true }
    onSilence()
  }

  /// This answer may only mean the line that was dropped just now, and the next one may let us in: after so many
  /// seconds. Nil: it means what it says. `asked`: how often it has been asked again by now. `isElsewhere`: the film's
  /// own address has led there, and may lead to another place now.
  fileprivate func pause(after answer: HTTPURLResponse, asked: Int, isElsewhere: Bool) -> Double? {
    let status = answer.statusCode
    let (droppedAt, isSilent) = lock.withLock { (self.droppedAt, wasSilent || fallsSilent) }
    guard Self.turnsAway.contains(status), let droppedAt else { return nil }
    let counted =
      status == 403
      ? (isElsewhere || !isSilent ? 0 : Self.countedByA403) : isElsewhere ? Self.countedElsewhere : Self.counted
    let left = droppedAt + counted - Self.now
    let later = answer.value(forHTTPHeaderField: "Retry-After").flatMap { SkyFetcher.seconds($0) } ?? 0
    guard left > 0, later <= counted else { return nil }
    let pause = Self.pause * Double(max(asked, 1)) * (status == 429 ? 2 : 1)
    // Once more at the end, for whoever counts that long.
    return min(max(later, pause), left + 0.05)
  }

  private func serve(_ caller: Int32) {
    var yes: Int32 = 1
    setsockopt(caller, SOL_SOCKET, SO_NOSIGPIPE, &yes, socklen_t(MemoryLayout<Int32>.size))
    let thread = Thread { [self] in
      guard let asked = Asked(from: caller), asked.path == path else {
        close(caller)
        return
      }
      _ = leaving.wait(timeout: .now() + 0.3)
      let passage = Passage(self, caller, asked)
      let isWanted = lock.withLock {
        if !isOver { passages[ObjectIdentifier(passage)] = passage }
        return !isOver
      }
      if isWanted { passage.begin() } else { close(caller) }
    }
    thread.name = "FilmRelay"
    thread.start()
  }

  fileprivate func isThrough(_ passage: Passage) {
    lock.withLock { _ = passages.removeValue(forKey: ObjectIdentifier(passage)) }
  }

  /// Where the redirects led, for the next request.
  fileprivate struct Place {
    var url: URL
    /// One of them has led to another server, and `Authorization` is for the film's own alone, as `SkyFetcher` has it.
    var hasLeft = false
  }

  fileprivate var whereItIs: Place {
    get { lock.withLock { place } ?? Place(url: film) }
    set { lock.withLock { place = newValue } }
  }

  /// Nobody is there any more. True: the film's own address may lead elsewhere by now.
  @discardableResult fileprivate func forgets(_ url: URL?) -> Bool {
    lock.withLock {
      guard let there = place?.url, there == url, there != film else { return false }
      place = nil
      return true
    }
  }

  /// `first`: the first byte, where it isn't the one the engine has asked for.
  fileprivate static func fill(_ request: inout URLRequest, _ asked: Asked, from first: Int64?, hasLeft: Bool) {
    request.setValue(nil, forHTTPHeaderField: "Authorization")
    for (name, value) in asked.headers where !hasLeft || name.lowercased() != "authorization" {
      request.setValue(value, forHTTPHeaderField: name)
    }
    // Unpacked on the way, its places would be others.
    request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
    if let first {
      request.setValue("bytes=\(first)-\(asked.last.map(String.init) ?? "")", forHTTPHeaderField: "Range")
    }
  }
}

/// What the engine has asked for.
private struct Asked {
  let method: String
  let path: String
  /// Without those that are between the engine and us.
  let headers: [(String, String)]
  /// The last byte it wants. Nil: all there are.
  let last: Int64?

  private static let ours: Set<String> = [
    "host", "connection", "proxy-connection", "keep-alive", "accept-encoding", "te", "trailer", "upgrade",
    "transfer-encoding", "content-length",
  ]

  init?(from caller: Int32) {
    var wait = timeval(tv_sec: 10, tv_usec: 0)
    setsockopt(caller, SOL_SOCKET, SO_RCVTIMEO, &wait, socklen_t(MemoryLayout<timeval>.size))
    var head = Data()
    var some = [UInt8](repeating: 0, count: 8192)
    while head.range(of: Data("\r\n\r\n".utf8)) == nil {
      let count = recv(caller, &some, some.count, 0)
      if count < 0, errno == EINTR { continue }
      guard count > 0, head.count < 1 << 17 else { return nil }
      head.append(contentsOf: some[..<count])
    }
    let lines = String(decoding: head, as: UTF8.self).components(separatedBy: "\r\n")
    let words = lines[0].split(separator: " ")
    guard words.count == 3, ["GET", "HEAD"].contains(words[0]) else { return nil }
    (method, path) = (String(words[0]), String(words[1]))
    var headers: [(String, String)] = []
    var last: Int64?
    for line in lines.dropFirst() {
      guard let colon = line.firstIndex(of: ":") else { continue }
      let name = String(line[..<colon])
      let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
      // `bytes=-5000` are the last ones, wherever they begin.
      if name.lowercased() == "range", !value.contains("=-") {
        last = value.split(separator: "-").dropFirst().first.flatMap { Int64($0) }
      }
      if !Self.ours.contains(name.lowercased()) { headers.append((name, value)) }
    }
    (self.headers, self.last) = (headers, last)
  }
}

/// One request of the engine's, and what comes back for it.
private final class Passage: NSObject, URLSessionDataDelegate, @unchecked Sendable {
  /// A server that lets us ask anew so often, and sends nothing each time, is the engine's to judge.
  private static let tries = 3
  /// `URLSession` has taken so much more than we have: then it doesn't wait for us, as an older system may not.
  private static let hoard: Int64 = 48 << 20

  private let relay: FilmRelay
  private let caller: Int32
  private let asked: Asked
  /// The session's. It stands still for as long as the engine takes nothing.
  private let queue = DispatchQueue(label: "FilmRelay")
  /// Never stands still.
  private let clock = DispatchQueue(label: "FilmRelay clock")
  private var ticks: DispatchSourceTimer?
  private var callerIsGone: DispatchSourceRead?
  private var session: URLSession?

  private let lock = NSLock()
  // Under the lock.
  private var task: URLSessionDataTask?
  private var isOver = false
  /// Since when nothing has come although the engine would take it, in seconds of the system's clock.
  private var waitsSince: Double?
  private var tried = 0
  private var passed: Int64 = 0
  private var isGone = false
  private var isLeaving = false
  /// The server has said no, so this is no line that it counts.
  private var isRefused = false
  /// Where it was asked for last. Nil once the server has answered there.
  private var silentPlace: URL?
  private var askedAt = 0.0

  // On `queue`.
  private var hasLeft = false
  /// The server has begun with what the engine wants.
  private var hasHead = false
  /// The answer's head, until its first bytes show that it isn't a playlist's.
  private var held: Data?
  /// The server hasn't said how much comes.
  private var isChunked = false
  private var next: Int64?
  private var size: Int64?
  /// How often it was asked again behind a refusal that may not have been meant.
  private var askedAgain = 0

  init(_ relay: FilmRelay, _ caller: Int32, _ asked: Asked) {
    (self.relay, self.caller, self.asked) = (relay, caller, asked)
  }

  private var now: Double { FilmRelay.now }

  private func newSession() -> URLSession {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
    configuration.urlCache = nil
    configuration.httpCookieStorage = nil
    configuration.httpShouldSetCookies = false
    configuration.urlCredentialStorage = nil
    // How long it may be silent is ours to say.
    configuration.timeoutIntervalForRequest = 86400
    let calls = OperationQueue()
    calls.maxConcurrentOperationCount = 1
    calls.underlyingQueue = queue
    return URLSession(configuration: configuration, delegate: self, delegateQueue: calls)
  }

  func begin() {
    let session = newSession()
    let isWanted = lock.withLock {
      self.session = session
      return !isOver
    }
    guard isWanted else {
      session.invalidateAndCancel()
      close(caller)
      return
    }
    let source = DispatchSource.makeReadSource(fileDescriptor: caller, queue: clock)
    source.setEventHandler { [weak self] in self?.looksAtTheCaller() }
    // Nobody uses the number any more by then.
    source.setCancelHandler { [caller, queue] in queue.async { close(caller) } }
    let ticks = DispatchSource.makeTimerSource(queue: clock)
    ticks.schedule(deadline: .now() + 0.25, repeating: 0.25, leeway: .milliseconds(100))
    ticks.setEventHandler { [weak self] in self?.looksAtTheLine() }
    clock.async { [self] in
      (callerIsGone, self.ticks) = (source, ticks)
      source.resume()
      ticks.resume()
      if lock.withLock({ isOver }) { cleanUp() }
    }
    queue.async { [self] in ask() }
  }

  /// From any thread. `breaksOff`: a body whose end nobody knows, and `URLSession` takes the line's end for it.
  func end(breaksOff: Bool = false) {
    let session = lock.withLock { () -> URLSession? in
      guard !isOver else { return nil }
      isOver = true
      if self.session != nil, !isGone {
        isLeaving = true
        relay.leaving.enter()
        if !isRefused, !hasAll { relay.hasDroppedALine(isSilent: false) }
      }
      return self.session
    }
    guard let session else { return }
    // A jump that comes right behind another says nothing about the server.
    relay.forgets(lock.withLock { now - askedAt >= relay.longPatience / 2 ? silentPlace : nil })
    if breaksOff {
      var reset = linger(l_onoff: 1, l_linger: 0)
      setsockopt(caller, SOL_SOCKET, SO_LINGER, &reset, socklen_t(MemoryLayout<linger>.size))
    } else {
      // Lets go of a `send` that stands.
      shutdown(caller, SHUT_RDWR)
    }
    session.invalidateAndCancel()
    relay.isThrough(self)
    clock.async { [self] in cleanUp() }
  }

  /// Under `lock`: all has come, though the system may not have said so yet.
  private var hasAll: Bool {
    guard let task, task.countOfBytesExpectedToReceive > 0 else { return false }
    return task.countOfBytesReceived >= task.countOfBytesExpectedToReceive
  }

  /// On `clock`.
  private func cleanUp() {
    callerIsGone?.cancel()
    ticks?.cancel()
    (callerIsGone, ticks) = (nil, nil)
  }

  /// It says nothing more once it has asked, so this is its end.
  private func looksAtTheCaller() {
    var some = [UInt8](repeating: 0, count: 256)
    let count = recv(caller, &some, some.count, MSG_DONTWAIT)
    if count == 0 || count < 0 && errno != EAGAIN && errno != EINTR { end() }
  }

  private func looksAtTheLine() {
    let (task, silence, tried, passed) = lock.withLock {
      (self.task, waitsSince.map { now - $0 } ?? 0, self.tried, self.passed)
    }
    guard let task else { return }
    if task.countOfBytesReceived - passed > Self.hoard { return end() }
    // One that was asked anew may need longer for its first byte.
    guard silence >= (tried == 0 ? relay.patience : relay.longPatience) else { return }
    if tried >= Self.tries { end() } else { queue.async { [self] in asksAnew(instead: task) } }
  }

  /// On `queue`. The bytes that came meanwhile are passed on by then.
  private func asksAnew(instead old: URLSessionDataTask) {
    guard next != nil, isCurrent(old), lock.withLock({ waitsSince.map { now - $0 >= relay.patience } == true }) else {
      return
    }
    // Over HTTP/2 all requests of a session share one line, and that is the dead one.
    let session = newSession()
    let (before, there, tried) = lock.withLock { () -> (URLSession?, URL?, Int) in
      guard !isOver else { return (session, nil, 0) }
      defer { self.session = session }
      waitsSince = now
      self.tried += 1
      return (self.session, silentPlace, self.tried)
    }
    before?.invalidateAndCancel()
    relay.hasDroppedALine(isSilent: true)
    // Twice nothing: it isn't the line.
    if tried > 1 { relay.forgets(there) }
    ask()
  }

  /// On `queue`: for the rest, where something has come already.
  private func ask() {
    let place = relay.whereItIs
    var request = URLRequest(url: place.url)
    request.httpMethod = asked.method
    hasLeft = place.hasLeft
    FilmRelay.fill(&request, asked, from: hasHead ? next : nil, hasLeft: hasLeft)
    guard let task = lock.withLock({ isOver ? nil : session?.dataTask(with: request) }) else { return }
    lock.withLock { (self.task, passed, silentPlace, askedAt, isRefused) = (task, 0, place.url, now, false) }
    task.resume()
  }

  /// On `queue`: the same once more, in a moment. Until then there is no line that could be silent.
  private func asksAgain(after pause: Double) {
    askedAgain += 1
    let isWatched = lock.withLock {
      defer { (task, waitsSince) = (nil, nil) }
      return waitsSince != nil
    }
    queue.asyncAfter(deadline: .now() + pause) { [self] in
      if isWatched { lock.withLock { waitsSince = now } }
      ask()
    }
  }

  private func isCurrent(_ task: URLSessionTask) -> Bool { lock.withLock { !isOver && self.task === task } }

  // MARK: what the server says

  func urlSession(
    _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
  ) {
    // A server must not make us read a file of this device.
    guard let there = newRequest.url.flatMap(Origin.init) else {
      completionHandler(nil)
      return end()
    }
    // Also where a later one leads back.
    hasLeft = hasLeft || there != relay.origin
    var request = newRequest
    FilmRelay.fill(&request, asked, from: hasHead ? next : nil, hasLeft: hasLeft)
    completionHandler(request)
  }

  func urlSession(
    _ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
  ) {
    guard isCurrent(dataTask), let answer = response as? HTTPURLResponse else { return completionHandler(.cancel) }
    let isGood = (200...299).contains(answer.statusCode)
    if !isGood {
      let there = lock.withLock { () -> URL? in
        isRefused = true
        return silentPlace
      }
      if let pause = relay.pause(after: answer, asked: askedAgain, isElsewhere: there != relay.film) {
        completionHandler(.cancel)
        return asksAgain(after: pause)
      }
      // The link behind the redirect was good for a while. The film's own address may lead to a new one.
      if relay.forgets(there) {
        completionHandler(.cancel)
        return ask()
      }
    }
    lock.withLock { silentPlace = nil }
    if isGood, let url = answer.url { relay.whereItIs = FilmRelay.Place(url: url, hasLeft: hasLeft) }
    let range = Range(answer)
    if hasHead {
      guard let next, range?.first == next, size == nil || range?.size == nil || range?.size == size else {
        completionHandler(.cancel)
        return end()
      }
    } else {
      let head = head(of: answer)
      if isGood, (range?.first ?? 0) == 0 {
        held = head
      } else if !send(head) {
        completionHandler(.cancel)
        return end()
      }
      hasHead = true
      // One that knows no ranges can't go on in the middle.
      (next, size) = (range?.first, range?.size)
    }
    lock.withLock { waitsSince = now }
    completionHandler(.allow)
  }

  func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
    guard isCurrent(dataTask) else { return }
    let wasSilent = lock.withLock {
      defer { (waitsSince, tried) = (nil, 0) }
      return tried > 0
    }
    if wasSilent { relay.hasSeenALineDie() }
    if let held {
      self.held = nil
      if data.count >= 7, HlsPlaylist.canBegin(with: data) {
        relay.onPlaylist()
        _ = send(Self.refusal(415, "Unsupported Media Type"))
        return end()
      }
      guard send(held) else { return end() }
    }
    guard send(isChunked ? Data("\(String(data.count, radix: 16))\r\n".utf8) + data + Data("\r\n".utf8) : data) else {
      return end()
    }
    if let next { self.next = next + Int64(data.count) }
    lock.withLock {
      passed += Int64(data.count)
      waitsSince = now
    }
  }

  func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
    guard isCurrent(task) else { return }
    if error == nil, hasHead {
      if let held { _ = send(held) }
      if isChunked { _ = send(Data("0\r\n\r\n".utf8)) }
      held = nil
      // All is sent, and it closes when it has read that.
      shutdown(caller, SHUT_WR)
      session.finishTasksAndInvalidate()
      lock.withLock { waitsSince = nil }
    } else if error != nil, !hasHead || next != nil, relay.forgets(lock.withLock { silentPlace }) {
      ask()
    } else {
      end(breaksOff: isChunked && held == nil)
    }
  }

  func urlSession(_ session: URLSession, didBecomeInvalidWithError error: (any Error)?) {
    let wasAwaited = lock.withLock {
      // One that was dropped with its line.
      guard self.session === session else { return false }
      isGone = true
      return isLeaving
    }
    if wasAwaited { relay.leaving.leave() }
  }

  // MARK: what the engine gets

  private static let told = [
    "Content-Type", "Content-Length", "Content-Range", "Accept-Ranges", "ETag", "Last-Modified", "Retry-After",
  ]

  private func head(of answer: HTTPURLResponse) -> Data {
    let packed = answer.value(forHTTPHeaderField: "Content-Encoding").map { $0.lowercased() != "identity" } == true
    // It was asked for the film as it is.
    if packed { return Self.refusal(406, "Not Acceptable") }
    var head = "HTTP/1.1 \(answer.statusCode) Relayed\r\n"
    for name in Self.told {
      // A line break in it would be a header of its own.
      if let value = answer.value(forHTTPHeaderField: name)?.filter({ !$0.isNewline }) {
        head += "\(name): \(value)\r\n"
      }
    }
    // Or a body that breaks off would look whole.
    isChunked = asked.method == "GET" && answer.value(forHTTPHeaderField: "Content-Length") == nil
    if isChunked { head += "Transfer-Encoding: chunked\r\n" }
    return Data((head + "Connection: close\r\n\r\n").utf8)
  }

  private static func refusal(_ status: Int, _ word: String) -> Data {
    Data("HTTP/1.1 \(status) \(word)\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".utf8)
  }

  /// Waits until the engine takes it. False: nobody is there any more.
  private func send(_ data: Data) -> Bool {
    data.withUnsafeBytes { bytes in
      var sent = 0
      while sent < bytes.count {
        let count = Darwin.send(caller, bytes.baseAddress! + sent, bytes.count - sent, 0)
        if count < 0, errno == EINTR { continue }
        guard count > 0 else { return false }
        sent += count
      }
      return true
    }
  }

  /// `Content-Range: bytes 5-9/10`, or a whole film.
  private struct Range {
    let first: Int64
    let size: Int64?

    init?(_ answer: HTTPURLResponse) {
      guard answer.statusCode == 206, let words = answer.value(forHTTPHeaderField: "Content-Range") else { return nil }
      let parts = words.lowercased().replacingOccurrences(of: "bytes", with: "").split(separator: "/")
      guard let first = parts.first?.split(separator: "-").first,
        let number = Int64(first.trimmingCharacters(in: .whitespaces))
      else { return nil }
      self.first = number
      size = parts.count > 1 ? Int64(parts[1].trimmingCharacters(in: .whitespaces)) : nil
    }
  }
}
