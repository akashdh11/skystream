/// Captions inside the picture that no playlist names. AVPlayer offers some with every stream that says nothing of
/// captions, and most have none. So nobody is offered them as a guess: while no subtitle of the stream is on they are
/// read unseen, and with the first line that has a sign in it they are a track, for as long as the source plays.
public struct HiddenCaptions: Equatable, Sendable {
  /// They have been seen.
  public private(set) var isFound = false

  public init() {}

  /// Where they are in AVPlayer's group. Nil: the playlist says itself what there is.
  public static func place(in renditions: [HlsStream.Rendition]) -> Int? { renditions.firstIndex(where: \.isAGuess) }

  /// `lines`: what AVPlayer has read. True once: now they are found.
  public mutating func read(_ lines: [[LegibleCues.Run]]) -> Bool {
    guard !isFound else { return false }
    // An encoder that has nothing to say sends empty pairs, and AVPlayer makes empty lines of them.
    isFound = lines.joined().contains { run in
      run.text.unicodeScalars.contains { !$0.properties.isWhitespace && $0.properties.generalCategory != .control }
    }
    return isFound
  }
}
