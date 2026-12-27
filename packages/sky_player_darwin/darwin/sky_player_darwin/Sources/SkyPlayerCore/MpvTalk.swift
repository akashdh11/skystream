/// `MpvPort`, with each answer brought back to whoever asked.
@MainActor
final class MpvTalk {
  typealias Answer = @MainActor (_ error: Int?, _ film: Int64?) -> Void

  private let port: any MpvPort
  /// How the properties stand behind the last word.
  private(set) var values: [String: MpvValue] = [:]
  /// See `MpvNews`.
  private(set) var age = 0.0
  private(set) var pictures = 0
  private var lastNumber = 0
  private var waiting: [Int: Answer] = [:]
  /// What was set that outlives a film.
  private var standing: [String: String]

  init(_ port: any MpvPort, standing: [String: String]) {
    self.port = port
    self.standing = standing
  }

  func listen() -> [MpvWord] {
    let news = port.listen()
    (values, age, pictures) = (news.values, news.age, news.pictures)
    return news.words
  }

  func isOn(_ property: String) -> Bool { values[property]?.flag == true }

  /// The number is the one that comes back with `answered`.
  @discardableResult
  func send(_ command: [String], options: [String: String] = [:], then answer: @escaping Answer = { _, _ in }) -> Int {
    lastNumber += 1
    waiting[lastNumber] = answer
    port.send(command, options: options, number: lastNumber)
    return lastNumber
  }

  /// The answer to `waits`.
  func goOn() { port.goOn() }

  /// `answer` finds the value in `values`, and nothing there is older than it.
  func ask(_ property: String, then answer: @escaping @MainActor () -> Void) {
    lastNumber += 1
    waiting[lastNumber] = { _, _ in answer() }
    port.ask(property, number: lastNumber)
  }

  func answered(_ number: Int, error: Int?, film: Int64?) { waiting.removeValue(forKey: number)?(error, film) }

  /// Nobody waits for an answer any more.
  func forget() { waiting = [:] }

  /// For the film that plays: mpv takes back what came with its `loadfile`.
  func set(_ property: String, to value: String) { port.set(property, to: value) }

  /// For all films, until it is something else. mpv hears of it only where it is new.
  func keep(_ property: String, at value: String) {
    guard standing[property] != value else { return }
    standing[property] = value
    port.set(property, to: value)
  }
}
