#if DEBUG
  import AVFoundation
  import OSLog

  #if canImport(UIKit)
    import UIKit
  #else
    import AppKit
  #endif

  /// Looks at the layers that show the players' pictures, a few hundred times a second: a black screen between two
  /// films lasts for some pictures only, and no snapshot tells of it.
  @MainActor
  final class PictureWatch {
    private var timer: Timer?
    private var blackSince: Double?
    private var longestBlack = 0.0
    private var hasSeenPicture = false
    private var hasSeenSampleLayer = false
    /// The last picture of what was open before, over the place of the next.
    private var hasSeenLast = false
    /// How far on AVPlayer was at most while its picture showed, in seconds.
    private var farthest = 0.0

    func start() {
      timer?.invalidate()
      (blackSince, longestBlack, hasSeenPicture, hasSeenSampleLayer, farthest) = (nil, 0, false, false, 0)
      hasSeenLast = false
      let timer = Timer(timeInterval: 0.004, repeats: true) { [weak self] _ in
        MainActor.assumeIsolated { self?.look() }
      }
      RunLoop.main.add(timer, forMode: .common)
      self.timer = timer
    }

    /// How long it was black at most, in milliseconds, and what has shown.
    func stop() -> [String: Any] {
      look()
      timer?.invalidate()
      timer = nil
      return [
        "longestBlackMs": Int(longestBlack * 1000), "picture": hasSeenPicture, "sampleLayer": hasSeenSampleLayer,
        "farthestMs": Int(farthest * 1000), "last": hasSeenLast,
      ]
    }

    private func look() {
      var isUp = false
      for container in Self.windows.flatMap(Self.containers) {
        see(container.layer, &isUp)
        if container.showsLast { (isUp, hasSeenLast) = (true, true) }
      }
      let now = CACurrentMediaTime()
      if isUp {
        hasSeenPicture = true
        blackSince = nil
      } else {
        let since = blackSince ?? now
        blackSince = since
        longestBlack = max(longestBlack, now - since)
      }
    }

    private func see(_ layer: CALayer?, _ isUp: inout Bool) {
      guard let layer, !layer.isHidden, layer.opacity > 0 else { return }
      if let shown = layer as? AVPlayerLayer, shown.isReadyForDisplay {
        isUp = true
        if let place = shown.player?.currentTime().seconds, place.isFinite { farthest = max(farthest, place) }
      }
      if let samples = layer as? AVSampleBufferDisplayLayer {
        // AetherEngine's own is what mustn't show on a Mac. mpv draws into one too, in a view of ours.
        if !(layer.superlayer?.delegate is SampleLayerView) { hasSeenSampleLayer = true }
        // Emptied for a jump it is no longer "ready", and its last picture stands all the same.
        // Emptied for good it goes on naming that picture too, so a black moment on this route may be
        // missed. A film of the screen tells for sure.
        if samples.isReadyForDisplay || samples.sampleBufferRenderer.displayedPixelBuffer() != nil { isUp = true }
      }
      for child in layer.sublayers ?? [] { see(child, &isUp) }
    }

    private static func containers(in view: NativeView) -> [PlayerContainerView] {
      if let container = view as? PlayerContainerView { return [container] }
      return view.subviews.flatMap(containers)
    }

    private static var windows: [NativeView] {
      #if canImport(UIKit)
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
      #else
        NSApplication.shared.windows.compactMap(\.contentView)
      #endif
    }
  }

  /// This process's own lines in the system's log.
  enum OwnLog {
    /// How many there are with each of `words`, and never a line itself.
    static func count(_ words: [String]) throws -> [String: Int] {
      var counts = Dictionary(uniqueKeysWithValues: words.map { ($0, 0) })
      for case let entry as OSLogEntryLog in try OSLogStore(scope: .currentProcessIdentifier).getEntries() {
        for word in words where entry.composedMessage.contains(word) { counts[word]! += 1 }
      }
      return counts
    }
  }
#endif
