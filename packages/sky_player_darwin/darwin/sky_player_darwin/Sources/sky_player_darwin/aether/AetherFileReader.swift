import AetherEngine
import Combine
import Foundation
import SkyPlayerCore

/// Hands AetherEngine the subtitle files beside a film.
@MainActor
final class AetherFileReader: SideFileReader {
  private unowned let backend: AetherBackend
  /// The lines of the first or the second subtitle are another file's from now on.
  var onShow: @MainActor (_ asSecond: Bool) -> Void = { _ in }

  init(_ backend: AetherBackend) { self.backend = backend }

  func read(
    _ file: URL, _ subtitle: SkySubtitle, asSecond: Bool, shows: @escaping @MainActor () -> Bool,
    then answer: @escaping @MainActor (SideFiles.Reading) -> Void
  ) {
    let track = ExternalSubtitleTrack(url: file, name: subtitle.label, language: subtitle.language)
    Task {
      switch SubtitleFormat(rawValue: file.pathExtension) {
      case .srt, .vtt, .ass: answer(await prepare(track, asSecond, shows))
      case .sup: answer(await decode(track, asSecond, shows))
      // Its FFmpeg is built without these two.
      case .smi, .sub, nil: answer(.failed)
      }
    }
  }

  func show(_ number: Int, asSecond: Bool) {
    onShow(asSecond)
    if asSecond {
      backend.engine.selectSecondarySubtitleTrack(index: number)
    } else {
      backend.engine.selectSubtitleTrack(index: number)
    }
  }

  func forget(_ number: Int) { backend.engine.removeExternalSubtitleTrack(id: number) }

  /// One line too long and the engine refuses the whole file. By itself it allows 8 KB, and a sign that is drawn, as
  /// typesetters do, has more. The store has seen to the size of the file.
  private static let limits = ExternalSubtitlePreparationPolicy(
    maximumFileBytes: SubtitleStore.limit * 2, maximumCueCount: 100_000, maximumCueBytes: SubtitleStore.limit * 2,
    maximumTextBytes: SubtitleStore.limit * 2)

  /// The engine reads it without changing anything, and then it shows in one step.
  private func prepare(
    _ track: ExternalSubtitleTrack, _ asSecond: Bool, _ shows: @MainActor () -> Bool
  ) async -> SideFiles.Reading {
    let (engine, mine) = (backend.engine, backend.number)
    while mine == backend.number {
      do {
        let prepared = try await engine.prepareExternalSubtitle(track, policy: Self.limits)
        guard mine == backend.number else { break }
        guard shows() else { return .isRead(engine.addExternalSubtitleTrack(track).id) }
        onShow(asSecond)
        return .isShown(try engine.commitExternalSubtitle(prepared, secondary: asSecond).id)
      } catch ExternalSubtitlePreparationError.stale {
        // Another subtitle was chosen meanwhile, or the film waits for its source or is opened anew. Behind its end the
        // engine takes none.
        if backend.isOver { return .isRead(engine.addExternalSubtitleTrack(track).id) }
        try? await Task.sleep(for: .milliseconds(250))
      } catch {
        break
      }
    }
    return .failed
  }

  /// Pictures, which the engine reads only by showing them, bit by bit while the film plays. `SubtitleStore` has seen that
  /// the file holds some.
  private func decode(
    _ track: ExternalSubtitleTrack, _ asSecond: Bool, _ shows: @MainActor () -> Bool
  ) async -> SideFiles.Reading {
    let (engine, mine) = (backend.engine, backend.number)
    let number = engine.addExternalSubtitleTrack(track).id
    guard shows(), !asSecond else { return .isRead(number) }
    show(number, asSecond: false)
    for await isLoading in engine.$isLoadingSubtitles.values where !isLoading { break }
    guard mine == backend.number else { return .failed }
    return engine.activeSubtitleTrackIndex == number ? .isShown(number) : .isRead(number)
  }
}
