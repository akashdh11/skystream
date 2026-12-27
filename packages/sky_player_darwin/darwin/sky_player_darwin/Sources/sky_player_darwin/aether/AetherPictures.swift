import AetherEngine
import Foundation
import ImageIO
import SkyPlayerCore
import UniformTypeIdentifiers

/// Small pictures of the film for the seek bar, out of what the engine has already. For those from further away it reads
/// a little of the film now and then, but not where it asks for that only once: there each of them is a request of ours.
@MainActor
final class AetherPictures: AetherPart {
  /// A picture from further away would show another scene.
  private static let nearby = 60.0

  private unowned let backend: AetherBackend
  private lazy var questions = SeekPictures(
    look: { [weak self] in await self?.picture(at: $0, maxWidth: $1) },
    rest: { [weak self] in await self?.backend.engine.releaseScrubPreviewDecoders() })

  private var farAway: FrameExtractor?

  init(_ backend: AetherBackend) { self.backend = backend }

  /// False where it is certain that there will never be one: a channel, and Dolby Vision that only the screen can turn
  /// into colours.
  private var canBe: Bool { !backend.engine.isLive && backend.engine.supportsCacheBackedStills }

  func willLoad(_ load: SkyLoad, _ options: inout LoadOptions) { end() }
  func complete(_ reading: inout BackendReading) { reading.hasPictures = backend.isLoaded ? canBe : nil }
  func end() {
    questions.end()
    guard let farAway else { return }
    self.farAway = nil
    Task { await farAway.shutdown() }
  }

  func ask(at seconds: Double, maxWidth: Int, then answer: @escaping @MainActor (Data?) -> Void) {
    guard canBe, maxWidth > 0 else { return answer(nil) }
    questions.ask(at: seconds, maxWidth: maxWidth, then: answer)
  }

  private func picture(at seconds: Double, maxWidth: Int) async -> Data? {
    let turn = turn
    let width = turn.map { Int(Double(maxWidth) * $0.widthOfHeight) } ?? maxWidth
    let frame = await backend.engine.scrubPreviewFrame(atSeconds: seconds, refined: false, maxWidth: width) { false }
    var picture = frame.flatMap { abs($0.actualSeconds - seconds) <= Self.nearby ? $0.image : nil }
    if picture == nil, !Task.isCancelled { picture = await pictureFromFarAway(at: seconds, width) }
    guard let picture else { return nil }
    return await Self.jpeg(picture, turn?.orientation ?? .up)
  }

  private func pictureFromFarAway(at seconds: Double, _ width: Int) async -> CGImage? {
    guard backend.readsOnce, backend.settings.options.seekPreviews, backend.engine.videoRoute == .loopback else {
      return nil
    }
    farAway = farAway ?? backend.engine.makeFrameExtractor()
    return await farAway?.thumbnail(at: seconds, maxWidth: width)
  }

  /// A phone films lying down and writes beside it how to turn that. AVPlayer does, and the engine's pictures are as the
  /// film was coded. Nil: nothing to turn.
  private var turn: (orientation: CGImagePropertyOrientation, widthOfHeight: Double)? {
    let track = backend.engine.currentAVPlayerItem?.tracks.lazy.compactMap(\.assetTrack).first {
      $0.mediaType == .video
    }
    guard let track, track.naturalSize.height > 0 else { return nil }
    let shape = track.naturalSize.width / track.naturalSize.height
    let matrix = track.preferredTransform
    switch (matrix.a, matrix.b) {
    case (0, 1): return (.right, shape)
    case (0, -1): return (.left, shape)
    case (-1, 0): return (.down, 1)
    default: return nil
    }
  }

  private nonisolated static func jpeg(_ image: CGImage, _ orientation: CGImagePropertyOrientation) async -> Data? {
    let data = NSMutableData()
    guard
      let file = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)
    else { return nil }
    let how: [CFString: Any] = [
      kCGImageDestinationLossyCompressionQuality: 0.7, kCGImagePropertyOrientation: orientation.rawValue,
    ]
    CGImageDestinationAddImage(file, image, how as CFDictionary)
    return CGImageDestinationFinalize(file) ? data as Data : nil
  }
}
