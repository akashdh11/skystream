import AVFoundation

/// What AVPlayer's item says of itself at one moment, on its own clock and in seconds.
///
/// The media server of the system answers these questions, and while a stream stalls it can take its time: seconds in
/// which the app would stand still. So they are asked on a queue of their own.
struct ItemLook: Sendable {
  let time: Double
  /// What one can seek in. Nil: nothing.
  let window: ClosedRange<Double>?
  /// All that is loaded, in pieces.
  let pieces: [ClosedRange<Double>]
  /// The program date of `time`.
  let date: Double?
  /// How far AVPlayer stays behind the stream's end.
  let holdBack: Double?
  /// So often it has found other addresses behind the numbers of its playlist, where somebody has asked for it.
  let refusals: Int

  static let queue = DispatchQueue(label: "dev.akash.skyplayer.item", qos: .userInitiated)

  @MainActor
  static func take(
    at item: AVPlayerItem, withRefusals: Bool = false, then hear: @escaping @MainActor (ItemLook) -> Void
  ) {
    queue.async {
      let look = ItemLook(item, withRefusals)
      DispatchQueue.main.async { MainActor.assumeIsolated { hear(look) } }
    }
  }

  private init(_ item: AVPlayerItem, _ withRefusals: Bool) {
    let time = item.currentTime().seconds
    self.time = time.isFinite ? time : 0
    window = item.seekableTimeRanges.last?.timeRangeValue.seconds
    pieces = item.loadedTimeRanges.compactMap(\.timeRangeValue.seconds)
    date = item.currentDate()?.timeIntervalSince1970
    let offset = item.recommendedTimeOffsetFromLive.seconds
    holdBack = offset.isFinite && offset > 0 ? offset : nil
    refusals = withRefusals ? item.errorLog()?.events.count { $0.errorStatusCode == -12312 } ?? 0 : 0
  }
}

extension AVPlayerItem {
  /// Where a film ends, asked in the same way. Nil: nobody knows, or it is a channel.
  func end() async -> Double? {
    await withCheckedContinuation { answer in
      ItemLook.queue.async {
        let end = self.duration.isNumeric ? self.seekableTimeRanges.last?.timeRangeValue.seconds?.upperBound : nil
        answer.resume(returning: end.flatMap { $0 > 0 ? $0 : nil })
      }
    }
  }
}

/// What the item loads and has chosen, asked in the same way.
struct ItemChoice: Sendable {
  /// The peak bitrate of the variant that it loads now.
  let bitrate: Double?
  /// The places in their groups. Nil: none.
  let sound: Int?
  let text: Int?

  @MainActor
  static func take(
    at item: AVPlayerItem, sounds: AVMediaSelectionGroup?, texts: AVMediaSelectionGroup?
  ) async -> ItemChoice {
    // Nobody changes a group.
    nonisolated(unsafe) let groups = (sounds, texts)
    return await withCheckedContinuation { answer in
      ItemLook.queue.async {
        let all = item.currentMediaSelection
        func place(in group: AVMediaSelectionGroup?) -> Int? {
          guard let group, let option = all.selectedMediaOption(in: group) else { return nil }
          return group.options.firstIndex(of: option)
        }
        answer.resume(
          returning: ItemChoice(
            bitrate: item.accessLog()?.events.last?.indicatedBitrate, sound: place(in: groups.0),
            text: place(in: groups.1)))
      }
    }
  }
}

extension ItemLook {
  /// The length of a segment, as AVPlayer goes by it: it stays three of them behind the last one.
  var segment: Double? { holdBack.map { $0 / 3 } }

  /// The piece that it plays in.
  private var piece: ClosedRange<Double>? { pieces.first { $0.lowerBound <= time + 1 && $0.upperBound >= time } }

  /// Where that one ends.
  var loaded: Double { piece?.upperBound ?? time }

  /// How much of it lies behind the picture. Nil: there is none.
  var behind: Double? { piece.map { max(time - $0.lowerBound, 0) } }
}

extension CMTimeRange {
  fileprivate var seconds: ClosedRange<Double>? {
    let (start, end) = (start.seconds, end.seconds)
    return start.isFinite && end.isFinite && start <= end ? start...end : nil
  }
}
