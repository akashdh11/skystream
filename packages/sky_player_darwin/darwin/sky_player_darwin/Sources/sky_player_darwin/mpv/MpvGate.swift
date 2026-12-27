#if DEBUG
  import Foundation
  import SkyMpv

  /// The gate's half for libmpv: one mpv that lives until the app ends. It decodes picture and sound for real, and puts
  /// out neither.
  @MainActor
  final class MpvGate {
    private var core: GateMpv?
    /// mpv's warnings and failures since it was made.
    private var problems: [String] = []

    var isMade: Bool { core != nil }

    func make() async throws {
      // libavcodec decodes the picture, not VideoToolbox: whose libavcodec that is, is the question.
      core = try await GateMpv.onQueue { try GateMpv(options: ["vo": "null", "ao": "null", "hwdec": "no"]) }
    }

    func play(_ url: URL) async throws {
      let core = try made()
      try await GateMpv.onQueue { try core.command("loadfile", url.absoluteString) }
    }

    /// How it plays at this moment. Nil when there is no mpv.
    func sample() async throws -> [String: Any?]? {
      guard let core else { return nil }
      let (now, said) = try await GateMpv.onQueue {
        let now: [String: Any?] = [
          "seconds": core.text("time-pos").flatMap(Double.init),
          "audioSeconds": core.text("audio-pts").flatMap(Double.init),
          "videoDecoder": core.text("current-tracks/video/decoder"),
          "audioDecoder": core.text("current-tracks/audio/decoder"),
          "hardwareDecoder": core.text("hwdec-current"),
          "decodedWidth": core.text("video-dec-params/w").flatMap(Int.init),
          "decodedSampleRate": core.text("audio-params/samplerate").flatMap(Int.init),
        ]
        return (now, core.problems())
      }
      problems += said
      return now.merging(["problems": problems]) { $1 }
    }

    func stop() async throws {
      let core = try made()
      try await GateMpv.onQueue { try core.command("stop") }
    }

    private func made() throws -> GateMpv {
      guard let core else { throw MpvCore.Failure(description: "there is no mpv yet") }
      return core
    }
  }

  /// mpv whose calls wait for it, so all of them are made in `onQueue`, never on the main thread. The player has
  /// `MpvCore` instead.
  private final class GateMpv {
    typealias Failure = MpvCore.Failure

    private static let queue = DispatchQueue(label: "dev.akash.skyplayer.gate.mpv")

    static func onQueue<T>(_ work: @escaping () throws -> T) async throws -> T {
      try await withCheckedThrowingContinuation { done in
        queue.async { done.resume(with: Result(catching: work)) }
      }
    }

    private let handle: OpaquePointer

    /// Starts an mpv that reads nobody's settings and scripts. `options` are set in their order.
    init(options: KeyValuePairs<String, String>) throws {
      guard let handle = mpv_create() else { throw Failure(description: "mpv_create gave nothing") }
      self.handle = handle
      do {
        // A build without Lua, as the iPhone's is, has no `osc` and no `ytdl` to switch off.
        for name in ["config", "load-scripts", "osc", "terminal", "ytdl"] {
          let code = mpv_set_option_string(handle, name, "no")
          if code != MPV_ERROR_OPTION_NOT_FOUND.rawValue { try Self.check(code, "option \(name)") }
        }
        for (name, value) in options {
          try Self.check(mpv_set_option_string(handle, name, value), "option \(name)")
        }
        // Never more than warnings: above that level mpv's log has the values of headers and keys.
        try Self.check(mpv_request_log_messages(handle, "warn"), "log level")
        try Self.check(mpv_initialize(handle), "start")
      } catch {
        mpv_terminate_destroy(handle)
        throw error
      }
    }

    private static func check(_ code: Int32, _ what: String) throws {
      if code < 0 { throw Failure(description: "mpv, \(what): \(String(cString: mpv_error_string(code)))") }
    }

    func command(_ words: String...) throws {
      var pointers = words.map { UnsafePointer<CChar>(strdup($0)) } + [nil]
      defer { for pointer in pointers { free(UnsafeMutablePointer(mutating: pointer)) } }
      try Self.check(mpv_command(handle, &pointers), words[0])
    }

    /// A property as text. Nil when mpv has none now.
    func text(_ property: String) -> String? {
      guard let value = mpv_get_property_string(handle, property) else { return nil }
      defer { mpv_free(value) }
      return String(cString: value)
    }

    /// The warnings and failures since the last call.
    func problems() -> [String] {
      var found: [String] = []
      while let event = mpv_wait_event(handle, 0)?.pointee, event.event_id != MPV_EVENT_NONE {
        if event.event_id == MPV_EVENT_LOG_MESSAGE, let data = event.data {
          let message = data.assumingMemoryBound(to: mpv_event_log_message.self).pointee
          let line = "\(String(cString: message.prefix)): \(String(cString: message.text))"
          found.append(line.trimmingCharacters(in: .newlines))
        } else if event.event_id == MPV_EVENT_END_FILE, let data = event.data {
          let end = data.assumingMemoryBound(to: mpv_event_end_file.self).pointee
          if end.reason == MPV_END_FILE_REASON_ERROR {
            found.append("ended: \(String(cString: mpv_error_string(end.error)))")
          }
        }
      }
      return found
    }
  }
#endif
