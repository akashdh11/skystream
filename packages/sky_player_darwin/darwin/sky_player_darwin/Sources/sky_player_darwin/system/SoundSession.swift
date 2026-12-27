#if os(iOS)
  import AVFoundation

  /// The app's sound session: one word after the other, and off the main thread, for the system can take some tenths of a
  /// second for each.
  enum SoundSession {
    private static let queue = DispatchQueue(label: "dev.akash.skyplayer.session", qos: .userInitiated)

    /// All of it: AetherEngine sets up the category once in the app's life, and the system forgets it when its sound
    /// service begins anew. As AetherEngine has it: with a policy for long films the system allows AVPlayer's layer no
    /// picture-in-picture.
    @Sendable static func takeForAFilm(_ session: AVAudioSession) throws {
      try session.setCategory(.playback, mode: .moviePlayback, policy: .default)
      try? session.setSupportsMultichannelContent(true)
      try session.setActive(true)
    }

    /// False: somebody has the sound who comes first, such as a phone call. Any other trouble is no reason not to play.
    static func ask(
      _ work: @escaping @Sendable (AVAudioSession) throws -> Void, then next: @escaping @MainActor (Bool) -> Void
    ) {
      queue.async {
        var isOurs = true
        do {
          try work(.sharedInstance())
        } catch {
          let refusals: [AVAudioSession.ErrorCode] = [.cannotInterruptOthers, .insufficientPriority]
          isOurs = !refusals.map(\.rawValue).contains((error as NSError).code)
        }
        DispatchQueue.main.async { [isOurs] in MainActor.assumeIsolated { next(isOurs) } }
      }
    }
  }
#endif
