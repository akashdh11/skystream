import AVFoundation

/// How many pictures a sample-buffer layer has brought to the screen. The layer answers later, so what comes back is
/// the answer to the question before: good enough for whoever asks once a second.
@MainActor
final class PictureCount {
  private var shown: Int?

  func ask(_ layer: AVSampleBufferDisplayLayer) -> Int? {
    Self.ask(layer) { [weak self] in self?.shown = $0 }
    return shown
  }

  /// For whoever can wait for the answer to this very question.
  static func ask(_ layer: AVSampleBufferDisplayLayer, then answer: @escaping @MainActor (Int?) -> Void) {
    layer.sampleBufferRenderer.loadVideoPerformanceMetrics { metrics in
      let shown = metrics.map { $0.totalNumberOfFrames - $0.numberOfDroppedFrames }
      DispatchQueue.main.async { MainActor.assumeIsolated { answer(shown) } }
    }
  }

  func forget() { shown = nil }
}
