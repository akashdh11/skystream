import XCTest

@testable import SkyPlayerCore

/// Stories that nobody thought of. Each one is made from its number, so what fails can be told again:
/// `tell(17, on: .iOS, aloud: true)` prints it.
@MainActor
final class RandomStoriesTests: XCTestCase {
  func testTheRulesHoldInStoriesNobodyThoughtOf() {
    for number: UInt64 in 0..<600 where !tell(number, on: .macOS) { return }
  }

  /// The same, and the app goes and comes back in between.
  func testTheRulesHoldOnAPhoneToo() {
    for number: UInt64 in 600..<1200 where !tell(number, on: .iOS) { return }
  }

  /// False: it broke a rule, and the ones after it would say the same.
  private func tell(_ number: UInt64, on platform: SkyPlatform, aloud: Bool = false) -> Bool {
    var dice = Dice(state: number)
    let rig = PlayerRig(platform: platform)
    rig.aether.route = [.aetherBypass, .aetherLoopback, .aetherSoftware].randomElement(using: &dice)
    rig.aether.stopsAtOnce = .random(using: &dice)
    rig.mpv.stopsAtOnce = .random(using: &dice)
    rig.aether.tracks = [
      SkyTrack(type: .audio, id: "a:1", label: "One"), SkyTrack(type: .text, id: "t:1", label: "Two"),
    ]
    let players = [rig.player(), rig.player()]
    var player = players[0]
    var seeks: Int64 = 0
    var told: [String] = []
    var isAway = false
    /// Somebody wanted to hear the film all the same.
    var hasPressedInCall = false
    // Each player has a setting of its own.
    var playsOutOfSight: Set<Int64> = []

    for _ in 0..<60 {
      let engine = rig.aether.phase == .idle ? rig.mpv : rig.aether
      let isThere = engine.phase != .idle && engine.delegate != nil
      let step = Step.allCases.randomElement(using: &dice)!
      if [.play, .press, .button].contains(step) { hasPressedInCall = true }
      told.append("\(rig.clock.now): \(step)")
      switch step {
      case .film: rig.open(player, .film(start: .random(using: &dice) ? nil : 300_000))
      case .channel:
        rig.aether.isLive = true
        rig.aether.window = 0...100
        rig.open(player, .hls())
      case .dash: rig.open(player, .dash())
      case .somebodyElse: player = players.randomElement(using: &dice)!
      case .stop: player.stop()
      case .play: player.play()
      case .pause: player.pause()
      case .seek:
        seeks += 1
        player.seek(toMs: .random(in: 0...600, using: &dice) * 1000, keyframe: false, seekId: seeks)
      case .edge: player.seekToLiveEdge()
      case .speed: player.change { $0.rate = [0.5, 1, 2, 4].randomElement(using: &dice)! }
      case .track: player.selectTrack(.text, id: ["t:1", "off", "auto"].randomElement(using: &dice)!)
      case .file: player.addSubtitle(SkySubtitle(url: URL(string: "https://films.example/a.srt")!)) { _ in }
      case .network: rig.clock.hasNetwork.toggle()
      case .wait: rig.run(.random(in: 0...20, using: &dice))
      case .away:
        isAway.toggle()
        if isAway { rig.registry.appIsAway() } else { rig.registry.appIsBack() }
      case .setting:
        let isOn = playsOutOfSight.remove(player.id) == nil
        if isOn { playsOutOfSight.insert(player.id) }
        player.change { $0.backgroundPlayback = isOn }
      case .letGo:
        rig.aether.isDone()
        rig.mpv.isDone()
      case .call:
        rig.clock.refusesSound = .random(using: &dice)
        // Or it is another app's sound, and nobody calls.
        rig.clock.isInCall = .random(using: &dice)
        let taken = [SkySoundWord.callBegins, .headphonesGone].randomElement(using: &dice)!
        let words = rig.clock.isInCall ? [.lineIsBusy] + (.random(using: &dice) ? [taken] : []) : [taken]
        for word in words.shuffled(using: &dice) { rig.registry.hear(word) }
        hasPressedInCall = false
        if rig.aether.phase == .playing || rig.mpv.phase == .playing {
          return fails(number, told + ["it is heard during a call"])
        }
      case .callEnds:
        rig.clock.refusesSound = false
        // Or only an alarm during the call is over.
        let isOver = rig.clock.isInCall && .random(using: &dice)
        let words = [SkySoundWord.callEnds(mayPlay: .random(using: &dice))] + (isOver ? [.lineIsFree] : [])
        for word in words.shuffled(using: &dice) {
          if word == .lineIsFree { rig.clock.isInCall = false }
          rig.registry.hear(word)
        }
      case .soundIsLost: rig.registry.hear(.isLost)
      case .soundIsSlow:
        rig.clock.givesSoundAtOnce.toggle()
        rig.clock.givesSound()
      case _ where !isThere: break
      case .comeUp: engine.comeUp()
      case .know: if engine.phase == .loading { engine.know() }
      case .stall: if engine.phase == .playing { engine.stall() }
      case .goOn: if engine.phase == .rebuffering { engine.goOn() }
      case .land: if engine.phase == .seeking { engine.land() }
      case .answer: engine.answerFiles(.random(using: &dice))
      case .lost: engine.fail(FailureMapper.lostConnection)
      case .decoder: engine.fail(FailureMapper.aether(kind: "softwarePipelineFailed"))
      case .refused: engine.fail(FailureMapper.http(403))
      case .breakDown: engine.breakDown()
      case .end: engine.end()
      case .ownLoad: if engine.phase == .playing { engine.beginOwnLoad(at: engine.position) }
      case .button: if .random(using: &dice) { engine.isPausedByTheSystem() } else { engine.playsOnByItself() }
      case .window: engine.shows(on: .random(using: &dice), .random(using: &dice))
      case .press: engine.press([.play, .pause, .next].randomElement(using: &dice)!)
      }

      let isOutOfSight = rig.registry.isOutOfSight
      for engine in [rig.aether, rig.mpv] where engine.phase == .playing {
        let owner = engine.delegate as? DarwinPlayer
        if isOutOfSight, !playsOutOfSight.contains(owner?.id ?? 0) {
          return fails(number, told + ["it is heard while the app is away"])
        }
        if rig.clock.isInCall, !hasPressedInCall { return fails(number, told + ["it is heard during a call"]) }
        let last = rig.outbox.snapshots(of: owner).last ?? .idle
        if last.paused || ![.opening, .buffering, .ready].contains(last.state) {
          told.append("it is heard, and Dart says \(last.state)\(last.paused ? ", paused" : "")")
          return fails(number, told)
        }
      }
      if rig.aether.phase == .playing, rig.mpv.phase == .playing { return fails(number, told + ["both are heard"]) }
    }
    rig.clock.hasNetwork = true
    (rig.clock.refusesSound, rig.clock.givesSoundAtOnce, rig.clock.isInCall) = (false, true, false)
    rig.clock.givesSound()
    rig.registry.appIsBack()
    if rig.clock.staysAwake, platform == .iOS || !players.contains(where: { shouldPlay($0, rig) }) {
      return fails(number, told + ["it still asks for time"])
    }
    player.play()
    rig.run(200)
    if aloud { print(told.joined(separator: "\n")) }
    let problems = rig.outbox.problems()
    return problems.isEmpty || fails(number, told + problems)
  }

  /// By what Dart has heard last.
  private func shouldPlay(_ player: DarwinPlayer, _ rig: PlayerRig) -> Bool {
    let last = rig.outbox.snapshots(of: player).last ?? .idle
    return !last.paused && [.opening, .buffering, .ready].contains(last.state)
  }

  private func fails(_ number: UInt64, _ told: [String]) -> Bool {
    XCTFail("story \(number):\n\(told.joined(separator: "\n"))")
    return false
  }

  private enum Step: CaseIterable {
    case film, channel, dash, somebodyElse, stop, play, pause, seek, edge, speed, track, file, network, wait
    case letGo, comeUp, know, stall, goOn, land, answer, lost, decoder, refused, breakDown, end, ownLoad, call, press
    case callEnds, away, window, setting, button, soundIsLost, soundIsSlow
  }

  /// SplitMix64.
  struct Dice: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
      state &+= 0x9E37_79B9_7F4A_7C15
      var mixed = state
      mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
      mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
      return mixed ^ (mixed >> 31)
    }
  }
}
