import Foundation

/// How fast a film comes in from the network, over the last seconds. One that has loaded enough takes little, so a small
/// number alone says nothing about the line.
public struct LineSpeed: Sendable {
  /// In seconds.
  private static let window = 5.0
  /// Less than this tells nothing: many servers begin an answer slowly, and the app asks while the film still opens.
  private static let least = 2.0

  /// All that had come by then.
  private var marks: [(at: Double, bytes: Int64)] = []

  public init() {}

  /// `bytes`: since the film was opened.
  public mutating func saw(_ bytes: Int64, at now: Double) {
    // Somebody has begun to count anew.
    if let last = marks.last, bytes < last.bytes || now < last.at { marks = [] }
    marks.append((now, bytes))
    while marks.count > 2, now - marks[1].at >= Self.window { marks.removeFirst() }
  }

  /// Nil: nobody has looked for long enough.
  public var bytesPerSecond: Int? {
    guard let first = marks.first, let last = marks.last, last.at - first.at >= Self.least else { return nil }
    return Int(Double(last.bytes - first.bytes) / (last.at - first.at))
  }
}

extension SkyStats {
  /// What tells the app whether a server gives as much as the film needs, by the same names on every engine.
  /// `length` is in seconds, `size` in bytes.
  public mutating func compare(network bytesPerSecond: Int?, size: Int64?, length: Double) {
    if let bytesPerSecond { extra["networkBytesPerSecond"] = "\(bytesPerSecond)" }
    if let size, size > 0, length > 0, let rate = Int(exactly: (Double(size) * 8 / length).rounded()) {
      extra["filmBitsPerSecond"] = "\(rate)"
    } else if let videoBitrate {
      // A file can say anything of itself.
      let (rate, isTooMuch) = videoBitrate.addingReportingOverflow(audioBitrate ?? 0)
      if !isTooMuch { extra["filmBitsPerSecond"] = "\(rate)" }
    }
  }
}
