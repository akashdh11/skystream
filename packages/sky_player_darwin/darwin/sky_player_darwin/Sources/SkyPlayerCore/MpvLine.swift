import Foundation

/// What a line in mpv's log says about the reading. mpv has no events for it, so these words are all there is. Our
/// build fetches with FFmpeg's own network code; the lines of curl aren't ours.
enum MpvLine {
  enum Meaning: Sendable, Equatable {
    /// The server has said no. What it was about says the next line.
    case status(Int)
    /// The connection is gone or doesn't come about, and the reader asks again.
    case trouble
    /// The same, and it goes on with the transfer that was cut off in the line before.
    case readsOn
    /// A transfer ended too early.
    case cutOff
    /// A packet isn't whole. That also comes at the healthy start of an HLS stream.
    case incomplete
    /// A part of the film was passed over.
    case leftOut
    /// It was about a subtitle.
    case beside
    case undecoded
    case noDecoder
  }

  /// `part`: what else has to stand in it.
  private struct Row {
    var start: String
    var part = ""
    var meaning: Meaning
  }

  private static let network = [
    Row(start: "Will reconnect at ", part: ", error=", meaning: .readsOn),
    Row(start: "Will reconnect at ", meaning: .trouble),
    Row(start: "Will retry at ", meaning: .trouble),
    Row(start: "Connection to ", part: " failed", meaning: .trouble),
    Row(start: "Failed to resolve hostname ", meaning: .trouble),
    Row(start: "Error reading HTTP response: ", meaning: .trouble),
    Row(start: "Stream ends prematurely at ", meaning: .cutOff),
    Row(start: "Failed to reconnect at ", meaning: .cutOff),
  ]

  private static let demuxer = [
    Row(start: "Failed to open fragment of playlist", meaning: .leftOut),
    Row(start: "Failed to open an initialization section", meaning: .leftOut),
    Row(start: "Error when loading first fragment of playlist", meaning: .leftOut),
    Row(start: "Reached max consecutive fragment open failures", meaning: .leftOut),
    Row(start: "Reached max manifest reloads", meaning: .leftOut),
    Row(start: "Segment ", part: " failed too many times, skipping", meaning: .leftOut),
    Row(start: "Failed to reload playlist ", meaning: .leftOut),
    Row(start: "Failed to open segment of playlist ", meaning: .beside),
    Row(start: "No subtitles in segment ", meaning: .beside),
    Row(start: "stream ", part: ": partial file", meaning: .incomplete),
    Row(start: "Packet corrupt ", meaning: .incomplete),
  ]

  private static let decoder = [
    Row(start: "Error while decoding frame", meaning: .undecoded),
    Row(start: "Error decoding audio", meaning: .undecoded),
    Row(start: "Failed to initialize a decoder", meaning: .noDecoder),
  ]

  /// `prefix`, `level` and `text` as in `mpv_event_log_message`.
  static func meaning(prefix: String, level: String, text: String) -> Meaning? {
    guard level == "warn" || level == "error" || level == "fatal" else { return nil }
    switch prefix {
    case "vd", "ad": return find(in: decoder, text[...])
    case "ffmpeg":
      guard let words = words(text) else { return nil }
      return status(words).map(Meaning.status) ?? find(in: network, words)
    case "ffmpeg/demuxer": return words(text).flatMap { find(in: demuxer, $0) }
    default: return nil
    }
  }

  /// FFmpeg says first who speaks: "http: ", "dash: ", "mov,mp4,m4a,3gp,3g2,mj2: ".
  private static func words(_ text: String) -> Substring? {
    text.range(of: ": ").map { text[$0.upperBound...] }
  }

  private static func find(in rows: [Row], _ words: Substring) -> Meaning? {
    rows.first { words.hasPrefix($0.start) && ($0.part.isEmpty || words.contains($0.part)) }?.meaning
  }

  /// "HTTP error 403 Forbidden"
  private static func status(_ words: Substring) -> Int? {
    let start = "HTTP error "
    guard words.hasPrefix(start) else { return nil }
    return Int(words.dropFirst(start.count).prefix { $0.isNumber }).flatMap { (400...599).contains($0) ? $0 : nil }
  }
}
