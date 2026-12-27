import Foundation

/// mpv's numbers for whoever looks behind the curtain.
enum MpvStats {
  /// Those that nobody needs otherwise.
  static let asked = ["video-bitrate", "audio-bitrate", "file-size"]

  static func read(
    _ values: [String: MpvValue], decoders: [SkyTrackType: String], picturesShown: Int?
  ) -> SkyStats {
    func number(_ value: MpvValue?) -> Int? {
      value?.number.flatMap { $0.isFinite ? Int(exactly: $0.rounded()) : nil }
    }
    let cache = values["demuxer-cache-state"]
    // "no" where the processor decodes, else the name of the way.
    let hardware = values["hwdec-current"]?.text
    var stats = SkyStats(
      route: .mpv,
      droppedFrames: (number(values["frame-drop-count"]) ?? 0) + (number(values["decoder-frame-drop-count"]) ?? 0),
      renderedFrames: picturesShown, videoDecoder: decoders[.video], audioDecoder: decoders[.audio],
      hardwareVideo: hardware.map { $0 != "no" }, videoBitrate: number(values["video-bitrate"]),
      audioBitrate: number(values["audio-bitrate"]), bufferedBytes: number(cache?["total-bytes"]).map(Int64.init))
    if let gamma = values["video-params/gamma"]?.text { stats.extra["gamma"] = gamma }
    // In bytes a second, mpv's own estimate.
    let rate = number(cache?["raw-input-rate"])
    if let rate { stats.extra["cache-speed"] = String(format: "%.1f Mbit/s", Double(rate) * 8 / 1e6) }
    stats.compare(
      network: rate, size: number(values["file-size"]).map(Int64.init),
      length: values["duration"]?.number ?? 0)
    return stats
  }
}
