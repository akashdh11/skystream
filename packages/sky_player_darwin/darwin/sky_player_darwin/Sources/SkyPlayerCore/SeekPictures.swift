import Foundation

/// The questions for a small picture while the viewer holds the seek bar. One picture is looked for at a time, each
/// question is answered once and in time, and a new place ends the one before.
@MainActor
public final class SeekPictures {
  public typealias Answer = @MainActor (Data?) -> Void

  /// Looks for the picture at a place, in seconds, at most so many pixels wide. It ends early when its task is cancelled.
  private let look: @MainActor (Double, Int) async -> Data?
  /// The viewer has let go of the bar.
  private let rest: @MainActor () async -> Void
  private let (patience, restsAfter): (Duration, Duration)

  private var place: (seconds: Double, maxWidth: Int)?
  private var work: Task<Void, Never>?
  /// What came too late for its answer.
  private var late: Data?
  private var answer: Answer?
  private var number = 0

  /// The port promises an answer within a second.
  public init(
    patience: Duration = .milliseconds(900), restsAfter: Duration = .seconds(3),
    look: @escaping @MainActor (Double, Int) async -> Data?, rest: @escaping @MainActor () async -> Void
  ) {
    (self.patience, self.restsAfter, self.look, self.rest) = (patience, restsAfter, look, rest)
  }

  public func ask(at seconds: Double, maxWidth: Int, then answer: @escaping Answer) {
    if let place, abs(place.seconds - seconds) < 1, place.maxWidth == maxWidth, work != nil || late != nil {
      // Begun anew by each question, a picture that takes a slow phone more than a second would never come.
      give(nil)
      self.answer = answer
      if let late {
        self.late = nil
        give(late)
      }
    } else {
      end()
      self.answer = answer
      place = (seconds, maxWidth)
      work = Task { [weak self, look] in
        let picture = await look(seconds, maxWidth)
        guard let self, !Task.isCancelled else { return }
        work = nil
        if self.answer == nil { late = picture } else { give(picture) }
      }
    }
    number += 1
    let mine = number
    Task { [weak self, patience, restsAfter] in
      try? await Task.sleep(for: patience)
      guard let self, number == mine else { return }
      give(nil)
      try? await Task.sleep(for: restsAfter)
      guard number == mine else { return }
      end()
      await rest()
    }
  }

  public func end() {
    work?.cancel()
    (work, late, place) = (nil, nil, nil)
    number += 1
    give(nil)
  }

  private func give(_ picture: Data?) {
    guard let answer else { return }
    self.answer = nil
    answer(picture)
  }
}
