import Foundation
import Network

/// A web server for one test, on a port of its own. Two of them are two origins.
final class TestServer: @unchecked Sendable {
  struct Request: Sendable {
    let path: String
    /// Their names in small letters.
    let headers: [String: String]
  }

  enum Step: Sendable {
    /// Sends an answer. `length` stands in its header, the size of the body where it is nil.
    case answer(Int, headers: [String: String] = [:], body: Data = Data(), length: Int? = nil)
    /// More of the body, or an answer as it goes over the line.
    case more(Data)
    case pause(milliseconds: Int)
    /// Says nothing more and leaves the connection open.
    case wait
    /// Sends more of the body until nobody listens any more.
    case goOn
    case hangUp
    /// As one whose process is gone. A client may take the other for the end of a body without a length.
    case breakOff
  }

  private let queue = DispatchQueue(label: "test server")
  private let listener: NWListener
  private let script: @Sendable (Request) -> [Step]
  private var connections: [NWConnection] = []
  private var seen: [Request] = []
  private var open = 0

  init(_ script: @escaping @Sendable (Request) -> [Step]) async throws {
    self.script = script
    listener = try NWListener(using: .tcp, on: .any)
    listener.newConnectionHandler = { [weak self] in self?.serve($0) }
    await withCheckedContinuation { ready in
      listener.stateUpdateHandler = { if $0 == .ready { ready.resume() } }
      listener.start(queue: queue)
    }
    listener.stateUpdateHandler = nil
  }

  func url(_ path: String, host: String = "127.0.0.1") -> URL {
    URL(string: "http://\(host):\(listener.port!.rawValue)\(path)")!
  }

  var requests: [Request] { queue.sync { seen } }
  /// Clients that are still connected.
  var openConnections: Int { queue.sync { open } }

  func stop() {
    queue.sync {
      listener.cancel()
      connections.forEach { $0.cancel() }
      connections = []
    }
  }

  private func serve(_ connection: NWConnection) {
    connections.append(connection)
    open += 1
    var isOpen = true
    connection.stateUpdateHandler = { [weak self] state in
      switch state {
      case .failed, .cancelled:
        if isOpen { self?.open -= 1 }
        isOpen = false
      default: break
      }
    }
    connection.start(queue: queue)
    read(connection, Data())
  }

  private func read(_ connection: NWConnection, _ before: Data) {
    connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isOver, error in
      guard let self else { return }
      let all = before + (data ?? Data())
      if let end = all.range(of: Data("\r\n\r\n".utf8)) {
        let request = Self.parse(all[..<end.lowerBound])
        seen.append(request)
        take(script(request)[...], on: connection)
        // A client that goes away shows as the end of what it sends.
        read(connection, Data(all[end.upperBound...]))
      } else if isOver || error != nil {
        connection.cancel()
      } else {
        read(connection, all)
      }
    }
  }

  private func take(_ steps: ArraySlice<Step>, on connection: NWConnection) {
    guard let step = steps.first else { return }
    let rest = steps.dropFirst()
    switch step {
    case .answer(let status, let headers, let body, let length):
      var head = "HTTP/1.1 \(status) \(status)\r\nContent-Length: \(length ?? body.count)\r\n"
      for (name, value) in headers { head += "\(name): \(value)\r\n" }
      connection.send(
        content: Data((head + "\r\n").utf8) + body,
        completion: .contentProcessed { [weak self] _ in self?.take(rest, on: connection) })
    case .more(let body):
      connection.send(
        content: body, completion: .contentProcessed { [weak self] _ in self?.take(rest, on: connection) })
    case .pause(let time):
      queue.asyncAfter(deadline: .now() + .milliseconds(time)) { [weak self] in self?.take(rest, on: connection) }
    case .wait: break
    case .goOn:
      connection.send(
        content: Data(repeating: 97, count: 1000),
        completion: .contentProcessed { [weak self] error in
          guard error == nil, let self else { return }
          queue.asyncAfter(deadline: .now() + 0.005) { self.take([.goOn], on: connection) }
        })
    case .hangUp: connection.cancel()
    case .breakOff: connection.forceCancel()
    }
  }

  private static func parse(_ head: Data) -> Request {
    let lines = String(decoding: head, as: UTF8.self).components(separatedBy: "\r\n")
    let headers = lines.dropFirst().compactMap { line -> (String, String)? in
      guard let colon = line.firstIndex(of: ":") else { return nil }
      return (line[..<colon].lowercased(), line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces))
    }
    return Request(
      path: String(lines[0].split(separator: " ")[1]), headers: Dictionary(headers) { first, _ in first })
  }
}
