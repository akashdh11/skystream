import Foundation

/// Hides what an engine forgets. Every load, a reload in the middle of a film too, starts at 0:00 without a length and
/// without seeks; the viewer would see the bar jump, and Dart would drop a seek that waits. One of these for each open.
public struct SnapshotKeeper: Sendable, Equatable {
  /// Until the load is through, no tracks go out either: the engine has none yet.
  public private(set) var isLoading = true
  public private(set) var isSeeking = false

  /// Where the seek goes. Nil: to the live edge.
  private var target: Int64?
  /// The last snapshot that showed how things are. Its position is the last place known, seen or not.
  private var kept = SkySnapshot()
  /// The place where a live stream is live, by the same snapshot. Nil: nobody knows.
  private var edge: Int64?
  /// One has said `ready`. Until then whatever the viewer waits for is still the opening.
  private var hasBeenReady = false

  public init(startMs: Int64?) { kept.positionMs = startMs ?? 0 }

  /// Where the viewer is, or wants to be: there every load begins. The last snapshot may not know it yet, since an
  /// engine can say in one breath that a seek has landed and that it has lost the film.
  public var placeMs: Int64 { target ?? kept.positionMs }

  /// The engine is told to load, or has just lost what it had: at a failure, and at mpv's `END_FILE`. `place`: only
  /// where that is another one than `placeMs`.
  public mutating func loadBegan(atMs place: Int64? = nil) {
    isLoading = true
    // On another clock the edge is anywhere.
    if let place { (kept.positionMs, edge) = (place, nil) }
  }

  /// The engine knows its source again: length or window, and tracks.
  public mutating func loadIsThrough() { isLoading = false }

  public mutating func seekTaken(toMs place: Int64?) {
    isSeeking = true
    target = place
  }

  public mutating func seekLanded() {
    if let target { kept.positionMs = target }
    isSeeking = false
    target = nil
  }

  /// The engine's snapshot as it may be seen. `hasClock`: false until the picture of a load is up, since the engine may
  /// not stand at the load's start yet. `aheadMs`: see `SkyReading`. Nobody has seen that part, so no load begins behind
  /// it.
  public mutating func show(_ engine: SkySnapshot, hasClock: Bool = true, aheadMs: Int64 = 0) -> SkySnapshot {
    let isOver = engine.state == .ended || engine.state == .failed
    var shown = engine
    var edge = engine.liveOffsetMs.map { engine.positionMs + $0 }

    if isLoading || isOver {
      // What the engine has found out already counts.
      if shown.durationMs == 0 { shown.durationMs = kept.durationMs }
      if !shown.isSeekable {
        shown.isSeekable = kept.isSeekable
        shown.isLive = shown.isLive || kept.isLive
        shown.atLiveEdge = kept.atLiveEdge
        shown.seekableStartMs = kept.seekableStartMs
        shown.seekableEndMs = kept.seekableEndMs
        edge = self.edge
      }
      shown.videoWidth = shown.videoWidth ?? kept.videoWidth
      shown.videoHeight = shown.videoHeight ?? kept.videoHeight
    }

    if engine.state == .ended {
      shown.positionMs = max(hasClock ? engine.positionMs : placeMs, kept.positionMs)
    } else if isSeeking || isLoading || isOver || !hasClock {
      shown.positionMs = placeMs
    }
    // The edge stays where it is, whatever place is shown.
    shown.liveOffsetMs = edge.map { max($0 - shown.positionMs, 0) }
    if let offset = shown.liveOffsetMs {
      shown.atLiveEdge = offset <= Int64(milliseconds: LiveTimeline.nearTheEdge)
    }
    if isLoading { shown.bufferedMs = 0 }
    shown.bufferedMs = max(shown.bufferedMs, shown.positionMs)
    // The engine's is about where it is itself.
    if isLoading || isSeeking || isOver || !hasClock || shown.bufferedFromMs ?? 0 > shown.positionMs {
      shown.bufferedFromMs = nil
    }

    if isOver { shown.isSeekable = false }
    if isSeeking, shown.state == .ready { shown.state = .buffering }
    if shown.state == .ready { hasBeenReady = true }
    if !hasBeenReady, shown.state == .buffering { shown.state = .opening }
    shown.playing = shown.playing && shown.state == .ready

    if !isLoading, !isOver {
      let place = kept.positionMs
      kept = shown
      if isSeeking { kept.positionMs = place } else if hasClock { kept.positionMs -= aheadMs }
      self.edge = edge
    }
    return shown
  }
}
