import AVFoundation
import SkyPlayerCore

/// Takes the subtitles of HLS over from AVPlayer: it reads and times them, and hands them to us instead of drawing them.
@MainActor
final class AetherHlsText: NSObject, AVPlayerItemLegibleOutputPushDelegate {
  /// All lines as far as they are known, whenever one changes.
  var onCues: ([SkyCue]) -> Void = { _ in }
  /// The lines of captions that nobody sees, see `HiddenCaptions`. False: these are others.
  var takesUnseen: ([[LegibleCues.Run]]) -> Bool = { _ in false }
  /// Whether AVPlayer has a text to read lines from.
  var isChosen: () -> Bool = { false }

  /// A line comes so long before its time, and the word that it ends so long before that. The times themselves are kept
  /// by whoever shows it.
  private static let lead = 1.0

  /// Whether the film is in a pause.
  var isStanding = false {
    didSet { if isStanding, !oldValue { asks() } }
  }

  private weak var item: AVPlayerItem?
  private var output: AVPlayerItemLegibleOutput?
  private var cues = LegibleCues()
  private var advance = lead
  private var asking: Task<Void, Never>?

  func join(_ item: AVPlayerItem) {
    leave()
    let output = AVPlayerItemLegibleOutput(mediaSubtypesForNativeRepresentation: [])
    output.suppressesPlayerRendering = true
    // The viewer's own looks are the app's business.
    output.textStylingResolution = .sourceAndRulesOnly
    output.advanceIntervalForDelegateInvocation = advance
    output.setDelegate(self, queue: .main)
    item.add(output)
    (self.item, self.output) = (item, output)
    asks()
  }

  func leave() {
    if let output {
      output.setDelegate(nil, queue: nil)
      item?.remove(output)
    }
    (item, output) = (nil, nil)
    forget()
  }

  /// Another text is chosen, or none.
  func forget() {
    asks()
    guard !cues.cues.isEmpty else { return }
    cues.flush()
    onCues([])
  }

  /// In a pause the line at a new place would come only with `play`, see `LineQuestions`. Another lead makes AVPlayer tell
  /// what shows.
  func asks() {
    asking?.cancel()
    guard isStanding, output != nil, isChosen() else { return }
    asking = Task { [weak self] in
      var questions = LineQuestions()
      var isOdd = true
      while !questions.isOver {
        try? await Task.sleep(nanoseconds: UInt64(LineQuestions.period * 1e9))
        guard !Task.isCancelled, let self, isStanding, cues.cues.isEmpty, let item, let output else { return }
        guard questions.look(isLoaded: item.isPlaybackLikelyToKeepUp) else { continue }
        output.advanceIntervalForDelegateInvocation = advance + (isOdd ? 0.001 : 0)
        isOdd.toggle()
      }
    }
  }

  /// Subtitles that show before their time have to be here before it. Less than nothing: they show later.
  func showsEarlier(bySeconds seconds: Double) {
    advance = Self.lead + max(seconds, 0)
    if output?.advanceIntervalForDelegateInvocation != advance {
      output?.advanceIntervalForDelegateInvocation = advance
    }
  }

  nonisolated func legibleOutput(
    _ output: AVPlayerItemLegibleOutput, didOutputAttributedStrings strings: [NSAttributedString],
    nativeSampleBuffers: [Any], forItemTime time: CMTime
  ) {
    let lines = strings.map(LegibleCues.Run.all)
    MainActor.assumeIsolated {
      guard output === self.output, !takesUnseen(lines) else { return }
      cues.take(lines, at: time.seconds)
      onCues(cues.cues)
    }
  }

  nonisolated func outputSequenceWasFlushed(_ output: AVPlayerItemOutput) {
    MainActor.assumeIsolated {
      if output === self.output { forget() }
    }
  }
}

extension LegibleCues.Run {
  fileprivate static func all(in line: NSAttributedString) -> [LegibleCues.Run] {
    var runs: [LegibleCues.Run] = []
    line.enumerateAttributes(in: NSRange(location: 0, length: line.length)) { look, range, _ in
      func value(_ key: CFString) -> Any? { look[NSAttributedString.Key(key as String)] }
      func isOn(_ key: CFString) -> Bool { (value(key) as? NSNumber)?.boolValue == true }
      runs.append(
        LegibleCues.Run(
          line.attributedSubstring(from: range).string, bold: isOn(kCMTextMarkupAttribute_BoldStyle),
          italic: isOn(kCMTextMarkupAttribute_ItalicStyle), underline: isOn(kCMTextMarkupAttribute_UnderlineStyle),
          argb: (value(kCMTextMarkupAttribute_ForegroundColorARGB) as? [NSNumber])?.map(\.doubleValue),
          linePercent: (value(kCMTextMarkupAttribute_OrthogonalLinePositionPercentageRelativeToWritingDirection)
            as? NSNumber)?.doubleValue))
    }
    return runs
  }
}
