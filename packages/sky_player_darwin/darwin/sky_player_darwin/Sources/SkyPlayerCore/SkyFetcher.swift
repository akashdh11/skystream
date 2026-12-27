import Foundation

/// The one way in which this package asks a server for anything itself: a file with subtitles, a look into a playlist.
/// It keeps nothing, no cookie and no answer, and nothing it says holds an address or a header.
public enum SkyFetcher {
  public struct Answer: Sendable, Equatable {
    public var data: Data
    /// False: there was more than the limit, and `data` is the beginning.
    public var isWhole: Bool
    /// Where the redirects have led.
    public var url: URL
    /// For a request to whatever this answer names. `Authorization` is gone once a redirect has left the first origin.
    public var headers: [String: String]
    public var marks: FilmMarks?
  }

  public enum Outcome: Sendable, Equatable {
    case answer(Answer)
    case failed(FailureMapper.Finding)
    /// The task that asked was cancelled.
    case cancelled
  }

  /// `headers` come from `RequestHeaders`, or from the answer that has named `url`. All of it, with its redirects, may
  /// take `seconds`, and no more than `bytes` are read. `isWanted` is asked with what has come so far: where it says no,
  /// that is the answer.
  public static func get(
    _ url: URL, headers: [String: String], seconds: Double, bytes: Int,
    isWanted: @escaping @Sendable (Data) -> Bool = { _ in true }
  ) async -> Outcome {
    guard let origin = Origin(url) else { return .failed(notOurs) }
    let transfer = Transfer(Answer(data: Data(), isWhole: true, url: url, headers: headers), origin, bytes, isWanted)
    return await withTaskCancellationHandler {
      await withCheckedContinuation { transfer.begin(seconds: seconds, $0) }
    } onCancel: {
      transfer.cancel()
    }
  }

  /// Whether the server lets us in: it is asked for the first bytes. Nil: it does, or its answer tells nothing of that.
  public static func refusal(of source: SkySource) async -> FailureMapper.Finding? {
    let headers = RequestHeaders.fields(for: source).merging(["Range": "bytes=0-\(WebPage.head - 1)"]) { $1 }
    let outcome = await get(source.url, headers: headers, seconds: 8, bytes: WebPage.head)
    if case .answer(let answer) = outcome, WebPage.isOne(answer.data) { return FailureMapper.pageInstead }
    guard case .failed(let finding) = outcome else { return nil }
    // Another way of asking may do, and that is the engine's.
    let isMeant = finding.failure.httpStatus.map { [401, 403, 404, 410].contains($0) } ?? false
    return finding.cause == .connection || isMeant ? finding : nil
  }

  /// `Retry-After`, in seconds or as a date.
  static func seconds(_ word: String, now: Date = Date()) -> Double? {
    let word = word.trimmingCharacters(in: .whitespaces)
    if let seconds = Double(word) { return seconds.isFinite && seconds >= 0 ? seconds : nil }
    return date(word).map { max($0.timeIntervalSince(now), 0) }
  }

  /// As a server writes it in a header.
  static func date(_ word: String) -> Date? {
    let reader = DateFormatter()
    reader.locale = Locale(identifier: "en_US_POSIX")
    reader.timeZone = TimeZone(identifier: "GMT")
    reader.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
    return reader.date(from: word)
  }

  /// A server must not make us read a file of this device, say, by a redirect.
  fileprivate static let notOurs = FailureMapper.url(NSURLErrorUnsupportedURL)
}

// However a line prints it, the address and the headers stay out of it.
extension SkyFetcher.Answer: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
  public var description: String { "Answer(\(data.count) bytes)" }
  public var debugDescription: String { description }
  public var customMirror: Mirror { Mirror(self, children: []) }
}

struct Origin: Equatable {
  let scheme: String
  let host: String
  let port: Int

  init?(_ url: URL) {
    guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
      let host = url.host()?.lowercased(), !host.isEmpty
    else { return nil }
    self.scheme = scheme
    self.host = host
    port = url.port ?? (scheme == "https" ? 443 : 80)
  }
}

/// One request with its redirects.
private final class Transfer: NSObject, URLSessionDataDelegate, @unchecked Sendable {
  /// All below is touched on it alone. The session calls its delegate there too.
  private let queue = DispatchQueue(label: "SkyFetcher")
  private let origin: Origin
  private let limit: Int
  private let isWanted: @Sendable (Data) -> Bool
  private var answer: SkyFetcher.Answer
  private var session: URLSession?
  private var asker: CheckedContinuation<SkyFetcher.Outcome, Never>?
  private var isCancelled = false

  init(
    _ answer: SkyFetcher.Answer, _ origin: Origin, _ limit: Int, _ isWanted: @escaping @Sendable (Data) -> Bool
  ) {
    self.answer = answer
    self.origin = origin
    self.limit = limit
    self.isWanted = isWanted
  }

  func begin(seconds: Double, _ asker: CheckedContinuation<SkyFetcher.Outcome, Never>) {
    queue.async { [self] in
      self.asker = asker
      if isCancelled { return finish(.cancelled) }
      let configuration = URLSessionConfiguration.ephemeral
      configuration.timeoutIntervalForResource = seconds
      configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
      configuration.urlCache = nil
      configuration.httpCookieStorage = nil
      configuration.httpShouldSetCookies = false
      configuration.urlCredentialStorage = nil
      let delegateQueue = OperationQueue()
      delegateQueue.maxConcurrentOperationCount = 1
      delegateQueue.underlyingQueue = queue
      let session = URLSession(configuration: configuration, delegate: self, delegateQueue: delegateQueue)
      self.session = session
      session.dataTask(with: request(URLRequest(url: answer.url))).resume()
    }
  }

  func cancel() {
    queue.async { [self] in
      isCancelled = true
      finish(.cancelled)
    }
  }

  private func finish(_ outcome: SkyFetcher.Outcome) {
    asker?.resume(returning: outcome)
    asker = nil
    session?.invalidateAndCancel()
    session = nil
  }

  private func request(_ request: URLRequest) -> URLRequest {
    var request = request
    request.setValue(nil, forHTTPHeaderField: "Authorization")
    for (name, value) in answer.headers { request.setValue(value, forHTTPHeaderField: name) }
    return request
  }

  /// `URLSession` takes some of our headers off, whether the redirect stays within the origin or not.
  func urlSession(
    _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
  ) {
    guard let next = newRequest.url.flatMap(Origin.init) else {
      completionHandler(nil)
      return finish(.failed(SkyFetcher.notOurs))
    }
    if next != origin { answer.headers = answer.headers.filter { $0.key.lowercased() != "authorization" } }
    completionHandler(request(newRequest))
  }

  func urlSession(
    _ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
  ) {
    let http = response as? HTTPURLResponse
    let status = http?.statusCode ?? 0
    guard (200...299).contains(status) else {
      completionHandler(.cancel)
      var finding = FailureMapper.http(status)
      finding.retryAfter = http?.value(forHTTPHeaderField: "Retry-After").flatMap { SkyFetcher.seconds($0) }
      return finish(.failed(finding))
    }
    answer.url = response.url ?? answer.url
    answer.marks = http.flatMap(FilmMarks.init)
    completionHandler(.allow)
  }

  func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
    let room = limit - answer.data.count
    answer.data.append(data.prefix(room))
    guard data.count > room || !isWanted(answer.data) else { return }
    answer.isWhole = false
    finish(.answer(answer))
  }

  func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
    guard let error else { return finish(.answer(answer)) }
    // The system refuses a redirect to a file by itself. For the mapper that code is a server's 403, which comes as an
    // answer here.
    if (error as? URLError)?.code == .noPermissionsToReadFile { return finish(.failed(SkyFetcher.notOurs)) }
    finish(FailureMapper.thrown(error).map(SkyFetcher.Outcome.failed) ?? .cancelled)
  }
}
