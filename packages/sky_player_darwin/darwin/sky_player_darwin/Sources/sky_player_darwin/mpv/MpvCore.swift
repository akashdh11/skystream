import Foundation
import SkyMpv
import SkyPlayerCore

/// mpv's C API behind `MpvPort`. One object owns one `mpv_handle`.
///
/// The main thread never waits for mpv: each call out is one that mpv carries out later, on its own thread. What mpv
/// says is read on a queue of its own, and lies in a mailbox until somebody listens.
@MainActor
final class MpvCore: MpvPort {
  struct Failure: Error, CustomStringConvertible {
    let description: String
  }

  var onNews: (@MainActor () -> Void)?

  private let handle: OpaquePointer
  private let reader: MpvReader

  /// `options` hold for every film, and are set in their order.
  init(options: [(name: String, value: String)]) throws {
    handle = try Self.start(options) { handle in
      // Never more than warnings: above that level mpv's log has the values of headers and keys.
      try Self.check(mpv_request_log_messages(handle, "warn"), "log level")
      for hook in MpvReader.Hook.allCases { try Self.check(mpv_hook_add(handle, 0, hook.rawValue, 0), "hook") }
      for property in MpvBackend.watched {
        try Self.check(mpv_observe_property(handle, 0, property.name, MPV_FORMAT_NODE), property.name)
      }
    }
    reader = MpvReader(handle)
    reader.begin { [weak self] in
      guard let self else { return }
      reader.mailbox.isAnswered()
      onNews?()
    }
  }

  deinit { reader.end() }

  private nonisolated static func start(
    _ options: [(name: String, value: String)], _ prepare: (OpaquePointer) throws -> Void = { _ in }
  ) throws -> OpaquePointer {
    guard let handle = mpv_create() else { throw Failure(description: "mpv_create gave nothing") }
    do {
      for (name, value) in options {
        try check(mpv_set_option_string(handle, name, value), "option \(name)")
      }
      try prepare(handle)
      try check(mpv_initialize(handle), "start")
    } catch {
      mpv_terminate_destroy(handle)
      throw error
    }
    return handle
  }

  private nonisolated static func check(_ code: Int32, _ what: String) throws {
    if code < 0 { throw Failure(description: "mpv, \(what): \(String(cString: mpv_error_string(code)))") }
  }

  // MARK: - MpvPort

  func listen() -> MpvNews { reader.mailbox.take() }

  func send(_ command: [String], options: [String: String], number: Int) {
    var words = command
    if !options.isEmpty {
      // With its length in bytes in front, a value may have anything in it.
      words.append(options.map { name, value in "\(name)=%\(value.utf8.count)%\(value)" }.joined(separator: ","))
    }
    var pointers = words.map { UnsafePointer<CChar>(strdup($0)) } + [nil]
    defer { for pointer in pointers { free(UnsafeMutablePointer(mutating: pointer)) } }
    refuse(mpv_command_async(handle, UInt64(number), &pointers), number)
  }

  func set(_ property: String, to value: String) {
    value.withCString { text in
      var text: UnsafePointer<CChar>? = text
      _ = mpv_set_property_async(handle, 0, property, MPV_FORMAT_STRING, &text)
    }
  }

  func ask(_ property: String, number: Int) {
    refuse(mpv_get_property_async(handle, UInt64(number), property, MPV_FORMAT_NODE), number)
  }

  func goOn() { reader.goOn() }

  /// What mpv doesn't even take it never answers.
  private func refuse(_ code: Int32, _ number: Int) {
    if code < 0 { reader.say(.answered(number, error: Int(code), film: nil)) }
  }

  // MARK: - versions

  /// The versions that libmpv, its FFmpeg and its libass say they are. It starts an mpv and waits for it, so not on the
  /// main thread.
  nonisolated static func versions() throws -> [String: String] {
    let handle = try start([("vo", "null"), ("ao", "null")])
    defer { mpv_terminate_destroy(handle) }
    func text(_ property: String) -> String {
      guard let value = mpv_get_property_string(handle, property) else { return "" }
      defer { mpv_free(value) }
      return String(cString: value)
    }
    return [
      "mpv": text("mpv-version"), "ffmpeg": text("ffmpeg-version"),
      "libass": String(format: "0x%08X", ass_library_version()),
    ]
  }
}

/// Reads what mpv says, on a queue of its own.
private final class MpvReader: @unchecked Sendable {
  /// Where mpv stands still until we let it go on.
  enum Hook: String, CaseIterable {
    /// Between two films, until all about the one before is read.
    case start = "on_before_start_file"
    /// Behind each film. If mpv has given it up, it may have nothing to play now and take its screen down. So then it
    /// waits for the main actor, which never waits for it.
    case end = "on_after_end_file"
  }

  let mailbox = MpvMailbox()
  private let handle: OpaquePointer
  private let queue = DispatchQueue(label: "dev.akash.skyplayer.mpv", qos: .userInitiated)
  /// Set once, before the first event.
  private var callMain: @MainActor () -> Void = {}
  /// How far the film is loaded, for the lines of the log.
  private var bufferEnd: Double?
  /// The last film to end had failed, or was a list.
  private var hasGivenUp = false
  /// The hook that waits for the main actor.
  private var held: UInt64?
  private static let urgent = Set(MpvBackend.watched.filter(\.isUrgent).map(\.name))

  init(_ handle: OpaquePointer) { self.handle = handle }

  func begin(_ callMain: @escaping @MainActor () -> Void) {
    self.callMain = callMain
    // mpv calls once, and then not again until somebody reads. It holds the reader until `end`.
    let me = Unmanaged.passRetained(self).toOpaque()
    mpv_set_wakeup_callback(handle, { Unmanaged<MpvReader>.fromOpaque($0!).takeUnretainedValue().wakeUp() }, me)
    wakeUp()
  }

  private func wakeUp() { queue.async { [self] in read() } }

  /// mpv ends on this queue, since that waits for its picture, which waits for the main thread. No call into it may
  /// follow.
  func end() {
    mpv_set_wakeup_callback(handle, nil, nil)
    queue.async { [self] in
      mpv_terminate_destroy(handle)
      Unmanaged.passUnretained(self).release()
    }
  }

  func goOn() {
    queue.async { [self] in
      guard let held else { return }
      self.held = nil
      mpv_hook_continue(handle, held)
    }
  }

  /// Takes everything there is, in one go.
  private func read() {
    var words: [MpvWord] = []
    var values: [(name: String, value: MpvValue?)] = []
    var isUrgent = false
    // There is only one at a time: mpv stands still in it.
    var hook: (place: Hook?, id: UInt64)?
    func say(_ word: MpvWord) {
      words.append(word)
      isUrgent = true
    }
    // What an event points to holds until the next call.
    while let event = mpv_wait_event(handle, 0)?.pointee, event.event_id != MPV_EVENT_NONE {
      let number = Int(event.reply_userdata)
      let error = event.error < 0 ? Int(event.error) : nil
      switch event.event_id {
      case MPV_EVENT_PROPERTY_CHANGE:
        guard let property = event.property else { break }
        values.append(property)
        if property.name == "demuxer-cache-state" { bufferEnd = property.value?["cache-end"]?.number }
        if Self.urgent.contains(property.name) { isUrgent = true }
      case MPV_EVENT_GET_PROPERTY_REPLY:
        if let property = event.property { values.append(property) }
        say(.answered(number, error: error, film: nil))
      case MPV_EVENT_COMMAND_REPLY:
        let result = event.data(mpv_event_command.self).flatMap { MpvValue($0.result) }
        say(.answered(number, error: error, film: result?["playlist_entry_id"]?.number.map { Int64($0) }))
      case MPV_EVENT_START_FILE:
        if let start = event.data(mpv_event_start_file.self) { say(.started(start.playlist_entry_id)) }
      case MPV_EVENT_FILE_LOADED: say(.loaded)
      case MPV_EVENT_SEEK: say(.seeks)
      case MPV_EVENT_PLAYBACK_RESTART: say(.shows)
      case MPV_EVENT_END_FILE:
        guard let end = event.data(mpv_event_end_file.self) else { break }
        hasGivenUp = end.code != nil
        say(.ended(end.playlist_entry_id, error: end.code))
      case MPV_EVENT_IDLE: say(.idle)
      case MPV_EVENT_HOOK:
        guard let event = event.data(mpv_event_hook.self) else { break }
        let place = Hook(rawValue: String(cString: event.name))
        if place == .end, hasGivenUp {
          held = event.id
          say(.waits)
        } else {
          hook = (place, event.id)
        }
      case MPV_EVENT_LOG_MESSAGE:
        guard let line = event.data(mpv_event_log_message.self) else { break }
        let (prefix, level) = (String(cString: line.prefix), String(cString: line.level))
        let text = String(cString: line.text)
        // With a wrong key hundreds come in a second. So nobody is called for one, and those that nobody would
        // understand stay here.
        if MpvBreak.knows(prefix: prefix, level: level, text: text) {
          words.append(.line(prefix: prefix, level: level, text: text, bufferEnd: bufferEnd))
        }
      default: break
      }
    }
    deliver(words, values, isUrgent: isUrgent)
    if let hook {
      if hook.place == .start { bufferEnd = nil }
      mpv_hook_continue(handle, hook.id)
    }
  }

  /// What mpv doesn't say by itself.
  func say(_ word: MpvWord) { queue.async { [self] in deliver([word], [], isUrgent: true) } }

  private func deliver(_ words: [MpvWord], _ values: [(name: String, value: MpvValue?)], isUrgent: Bool) {
    guard mailbox.put(words, values, isUrgent: isUrgent) else { return }
    let callMain = callMain
    DispatchQueue.main.async { MainActor.assumeIsolated(callMain) }
  }
}

extension mpv_event {
  fileprivate func data<Data>(_ type: Data.Type) -> Data? { data?.assumingMemoryBound(to: type).pointee }

  fileprivate var property: (name: String, value: MpvValue?)? {
    guard let property = data(mpv_event_property.self) else { return nil }
    let node = property.format == MPV_FORMAT_NODE ? property.data?.assumingMemoryBound(to: mpv_node.self) : nil
    return (String(cString: property.name), node.flatMap { MpvValue($0.pointee) })
  }
}

extension mpv_event_end_file {
  /// A playlist whose films mpv would play one by one is nothing for us: a format that it doesn't know.
  fileprivate var code: Int? {
    switch reason {
    case MPV_END_FILE_REASON_ERROR: Int(error)
    case MPV_END_FILE_REASON_REDIRECT: Int(MPV_ERROR_UNKNOWN_FORMAT.rawValue)
    default: nil
    }
  }
}

extension MpvValue {
  /// Nil for a property that has no value now.
  fileprivate init?(_ node: mpv_node) {
    switch node.format {
    case MPV_FORMAT_FLAG: self = .flag(node.u.flag != 0)
    case MPV_FORMAT_INT64: self = .number(Double(node.u.int64))
    case MPV_FORMAT_DOUBLE: self = .number(node.u.double_)
    case MPV_FORMAT_STRING: self = .text(String(cString: node.u.string))
    case MPV_FORMAT_NODE_ARRAY:
      let list = node.u.list.pointee
      self = .list((0..<Int(list.num)).compactMap { MpvValue(list.values[$0]) })
    case MPV_FORMAT_NODE_MAP:
      let list = node.u.list.pointee
      let pairs = (0..<Int(list.num)).compactMap { place in
        MpvValue(list.values[place]).map { (String(cString: list.keys[place]!), $0) }
      }
      self = .map(Dictionary(pairs) { $1 })
    default: return nil
    }
  }
}
