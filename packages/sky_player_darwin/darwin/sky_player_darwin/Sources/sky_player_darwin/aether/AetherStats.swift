import AVFoundation
@_spi(Diagnostics) import AetherEngine
import Combine
import SkyPlayerCore

/// What decodes the film, and the numbers for whoever looks behind the curtain. Nobody is told of them: they are read
/// when somebody asks.
@MainActor
final class AetherStats: AetherPart {
  private unowned let backend: AetherBackend
  private var told: [SkyTrackType: String] = [:]
  private let pictures = PictureCount()
  private var speed = LineSpeed()
  /// All that has come of this load, but for what was there before it.
  private(set) var fetched: Int64 = 0
  /// What the engine said last. A film that it opens anew has a new reader, and that counts from 0.
  private var counted: Int64 = 0
  /// When the last of it came, or when this load began.
  private var cameAt = ProcessInfo.processInfo.systemUptime
  /// What the engine's ledger had for the film's reader at the last look.
  private var inLedger: Int64 = 0
  private var sink: AnyCancellable?

  init(_ backend: AetherBackend) {
    self.backend = backend
    // Once a second.
    sink = backend.engine.diagnostics.$liveTelemetry.sink { [weak self] in
      guard let self, let telemetry = $0 else { return }
      let bytes = bytes(telemetry)
      let now = ProcessInfo.processInfo.systemUptime
      let more = bytes < counted ? bytes : bytes - counted
      counted = bytes
      if more > 0 { (fetched, cameAt) = (fetched + more, now) }
      speed.saw(bytes, at: now)
    }
  }

  /// So long nothing has come from the network, in seconds, and that holds now. The engine's telemetry says it only once a
  /// second, and a line that has brought something since would count as silent. Its ledger has each packet at once.
  var silentFor: Double {
    let now = ProcessInfo.processInfo.systemUptime
    let counted = SourceReaderByteLedger.shared.snapshot()["pump"]?.network ?? 0
    if counted != inLedger { (inLedger, cameAt) = (counted, now) }
    return now - cameAt
  }

  /// AVPlayer reads remote HLS by itself.
  private func bytes(_ telemetry: LiveTelemetry) -> Int64 {
    let isBypass = backend.engine.videoRoute == .remoteBypass
    return isBypass ? telemetry.networkTransferredBytes ?? 0 : telemetry.demuxerBytesFetched
  }

  func willLoad(_ load: SkyLoad, _ options: inout LoadOptions) { end() }
  func didLoad(_ probe: SourceProbe?) {
    // The last film may have sent a late word.
    (fetched, counted, cameAt) = (0, 0, ProcessInfo.processInfo.systemUptime)
    tellDecoders()
  }
  func didReload() {
    cameAt = ProcessInfo.processInfo.systemUptime
    tellDecoders()
  }

  func end() {
    told = [:]
    (speed, fetched, counted) = (LineSpeed(), 0, 0)
    pictures.forget()
  }

  private func tellDecoders() {
    let engine = backend.engine
    for (type, name) in [(SkyTrackType.video, engine.activeVideoDecoder), (.audio, engine.activeAudioDecoder)] {
      guard let name, name != told[type] else { continue }
      told[type] = name
      let isHardware = type == .video && Self.isHardware(name)
      backend.tell { $0.backend(backend, didSelectDecoder: name, for: type, isHardware: isHardware) }
    }
  }

  /// The engine says it in its name for the decoder: `VideoToolbox HEVC (HW)`, `dav1d AV1 (SW)`.
  private static func isHardware(_ decoder: String) -> Bool { decoder.hasSuffix("(HW)") }

  /// None of it can hold an address.
  func read(_ route: SkyRoute?) -> SkyStats {
    let engine = backend.engine
    let telemetry = engine.liveTelemetry
    let sound = engine.audioTracks.first { $0.id == engine.activeAudioTrackIndex }
    var stats = SkyStats(
      route: route, droppedFrames: telemetry?.droppedFrameCount ?? 0, videoDecoder: engine.activeVideoDecoder,
      audioDecoder: engine.activeAudioDecoder, hardwareVideo: engine.activeVideoDecoder.map(Self.isHardware),
      videoBitrate: Self.known(engine.sourceVideoBitrate), audioBitrate: sound.flatMap { Self.known($0.bitrate) },
      bufferedBytes: telemetry?.cachedBytes)
    // AVPlayer has no such number.
    if route == .aetherSoftware { stats.renderedFrames = backend.sampleLayer.flatMap(pictures.ask) }
    stats.compare(network: speed.bytesPerSecond, size: backend.size, length: backend.length)
    if engine.airPlayPictureStaysLocal { stats.extra["airPlay"] = "sound" }
    if let fps = telemetry?.observedFps { stats.extra["fps"] = String(format: "%.1f", fps) }
    return stats
  }

  /// The engine says 0 for what the file doesn't tell.
  private static func known(_ bitrate: Int64) -> Int? { bitrate > 0 ? Int(bitrate) : nil }
}
