import Foundation

/// The qualities to choose from while AVPlayer plays remote HLS, and the bitrate limit that stands for each.
///
/// AVPlayer isn't told which variant to play. It gets a limit, and may take every variant below it. Two of one height
/// can't be told apart that way, so they are one track, but for the frame rate: a viewer sees 50 frames.
public struct QualityLadder: Equatable, Sendable {
  /// A variant as the master playlist declares it. Nil is what it doesn't say; one with sound alone has no height.
  public struct Variant: Equatable, Sendable {
    public var width: Int?
    public var height: Int?
    /// Bits per second.
    public var peakBitrate: Int?
    public var frameRate: Double?
    public var codec: String?
    /// As in `SkyTrack`.
    public var hdr: String?

    public init(
      width: Int? = nil, height: Int? = nil, peakBitrate: Int? = nil, frameRate: Double? = nil, codec: String? = nil,
      hdr: String? = nil
    ) {
      self.width = width
      self.height = height
      self.peakBitrate = peakBitrate
      self.frameRate = frameRate
      self.codec = codec
      self.hdr = hdr
    }
  }

  /// Highest first. None is `selected`: that hangs on what AVPlayer plays.
  public let tracks: [SkyTrack]

  /// The variants a limit can stand for.
  private let steps: [Step]
  /// Nobody has said yet what there is.
  private let isUnknown: Bool

  public init(_ variants: [Variant]) {
    isUnknown = variants.isEmpty
    steps = variants.compactMap(Step.init)
    let rows = Dictionary(grouping: steps) { Row(height: $0.height, isFast: $0.frames > 30) }
    var peaks: Set<Int> = []
    tracks = rows.sorted { $0.key > $1.key }.compactMap { row, steps in
      // Two tracks with one limit would be one choice, under one id.
      guard let best = steps.max(by: { $0.peak < $1.peak }), peaks.insert(best.peak).inserted else { return nil }
      let hdr = Set(steps.map(\.variant.hdr))
      return SkyTrack(
        type: .video, id: "v:\(best.peak)", label: "\(row.height)p" + (row.isFast ? "\(best.frames)" : ""),
        codec: best.variant.codec, width: best.variant.width, height: row.height, frameRate: best.variant.frameRate,
        bitrate: best.peak, hdr: hdr.count == 1 ? best.variant.hdr : nil)
    }
  }

  /// Bits per second for a track the viewer picked. Nil for automatic quality, or a track that isn't there.
  public func cap(forTrack id: String) -> Int? {
    tracks.first { $0.id == id }?.bitrate
  }

  /// Bits per second for automatic quality that stays at `maxHeight`: the best variant that isn't taller, or the
  /// lowest one where all are. Nil: no limit.
  public func cap(maxHeight: Int?) -> Int? {
    guard let maxHeight else { return nil }
    let allowed = steps.filter { $0.height <= maxHeight }.map(\.peak).max()
    return allowed ?? steps.min { ($0.height, $0.peak) < ($1.height, $1.peak) }?.peak
  }

  /// What AVPlayer is told. Nil: nothing.
  public struct Limit: Equatable, Sendable {
    /// Lines. Told one, AVPlayer no longer looks at the size of its view: it takes the best up to there, also for a small
    /// one (27.3).
    public var height: Int?
    /// Bits per second. AVPlayer still takes no more than fills its view.
    public var peak: Int?

    public init(height: Int? = nil, peak: Int? = nil) { (self.height, self.peak) = (height, peak) }
  }

  /// The limit of automatic quality. `wanted` is the greatest height that the viewer or the app allows. `screen` and `view`
  /// are how many lines a picture has there, as in `ScreenCover`; nil: nobody knows.
  ///
  /// AVPlayer goes by the size of its view, and the screen only cuts off what is too much for it. So that is the bitrate
  /// alone, unless a taller picture has a lower one. But by itself AVPlayer still takes 1080p for a picture of 1600 lines
  /// (27.3), so where 1080p is too little for the view it is told the height. Before anybody knows the qualities only a
  /// height can be told.
  public func limit(wanted: Int?, screen: Int?, view: Int?) -> Limit {
    let enough = height(for: screen)
    if let wanted, wanted <= enough ?? .max { return told(wanted) }
    if let view, ScreenCover.needsMoreThanUsual(view), let height = height(for: view) ?? steps.map(\.height).max() {
      return told(min(height, enough ?? .max))
    }
    guard let enough else { return Limit() }
    guard let peak = cap(maxHeight: enough) else { return Limit(height: isUnknown ? enough : nil) }
    let taller = steps.filter { $0.height > enough }
    if taller.isEmpty { return Limit() }
    return Limit(height: taller.contains { $0.peak <= peak } ? enough : nil, peak: peak)
  }

  private func told(_ height: Int) -> Limit { Limit(height: height, peak: cap(maxHeight: height)) }

  private func height(for lines: Int?) -> Int? {
    ScreenCover.height(of: steps.map { ($0.variant.width, $0.height) }, for: lines)
  }

  /// The track that AVPlayer loads now. `bitrate` is what its access log calls indicated: the peak of the variant. Nil for
  /// one with sound alone, and before it knows.
  public func track(loading bitrate: Double) -> String? {
    guard let peak = Int(exactly: bitrate.rounded()), let step = steps.first(where: { $0.peak == peak }) else {
      return nil
    }
    // Under the best of its height, as in `tracks`.
    let twins = steps.filter { $0.height == step.height && ($0.frames > 30) == (step.frames > 30) }
    return twins.map(\.peak).max().map { "v:\($0)" }
  }

  private struct Step: Equatable, Sendable {
    let variant: Variant
    let height: Int
    let peak: Int
    /// Whole frames per second, since 29.97 and 59.94 are called 30 and 60. 0 where nothing is declared.
    let frames: Int

    init?(_ variant: Variant) {
      guard let height = variant.height, height > 0, let peak = variant.peakBitrate, peak > 0 else { return nil }
      self.variant = variant
      self.height = height
      self.peak = peak
      frames = Int(exactly: (variant.frameRate ?? 0).rounded()) ?? 0
    }
  }

  private struct Row: Hashable, Comparable {
    let height: Int
    let isFast: Bool

    static func < (a: Row, b: Row) -> Bool {
      a.height == b.height ? !a.isFast && b.isFast : a.height < b.height
    }
  }
}
