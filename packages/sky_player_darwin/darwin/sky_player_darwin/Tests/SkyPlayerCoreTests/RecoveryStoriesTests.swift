import XCTest

@testable import SkyPlayerCore

/// `DarwinPlayer` on engines that behave as badly as the real ones.
@MainActor
class RecoveryStoriesTests: XCTestCase {
  /// One film or one channel on `engine`.
  fileprivate func shell(_ engine: Engine) -> Shell { Shell(engine, StoryBackend.self) }

  // MARK: a DASH film whose server is gone for twenty seconds in the middle

  func testAFilmGoesOnWhereItStoppedWhenItsServerComesBack() {
    for isHasty in [false, true] {
      for endComesFirst in [false, true] {
        for ahead in [6.0, 30, 100] {
          for start in [100.0, 101.3, 103.9] {
            let name = "hasty \(isHasty), end first \(endComesFirst), \(ahead) s ahead, from \(start)"
            let mpv = FakeMpv(ahead: ahead, isHasty: isHasty, endComesFirst: endComesFirst) {
              (start..<start + 20).contains($0) ? .refusing : .up
            }
            let shell = self.shell(mpv)
            shell.run(until: 700)
            XCTAssertEqual(shell.events.map(\.what), ["network, still trying", "ended"], name)
            XCTAssertEqual(mpv.lost, [], "\(name): it left out a part of the film")
            XCTAssertEqual(shell.problems, [], name)
            XCTAssertLessThan(shell.now, 640, "\(name): twenty seconds away, and it took much longer")
          }
        }
      }
    }
  }

  func testAFilmWhoseServerStaysAwayFailsOnceAfterAMinute() {
    for isHasty in [false, true] {
      let shell = self.shell(FakeMpv(ahead: 30, isHasty: isHasty) { $0 >= 100 ? .refusing : .up })
      shell.run(until: 700)
      XCTAssertEqual(shell.events.map(\.what), ["network, still trying", "network"])
      XCTAssertEqual(shell.now, 190, accuracy: 4, "thirty seconds of buffer and the minute")
      XCTAssertEqual(shell.last.positionMs, 130_000, accuracy: 4000, "the next mirror goes on from there")
      XCTAssertEqual(shell.last.durationMs, 600_000)
      XCTAssertEqual(shell.problems, [])
    }
  }

  /// The connections are dead, and mpv waits on them for ever without a word.
  func testAFilmWhoseConnectionDiesSilentlyGoesOn() {
    let mpv = FakeMpv(ahead: 30) { (100..<120).contains($0) ? .mute : .up }
    let shell = self.shell(mpv)
    shell.run(until: 700)
    XCTAssertEqual(shell.events.map(\.what), ["network, still trying", "ended"])
    XCTAssertEqual(mpv.lost, [])
    XCTAssertEqual(shell.problems, [])
    XCTAssertLessThan(shell.now, 610)
  }

  func testAFilmWhoseLinkRunsOutSaysSoWhenThePictureGetsThere() {
    // What says no may say yes a minute later. What is gone may only be one part, and a few seconds show that.
    for (status, end) in [(403, 190.0), (410, 134)] {
      let shell = self.shell(FakeMpv(ahead: 30) { $0 >= 100 ? .status(status) : .up })
      shell.run(until: 700)
      XCTAssertEqual(shell.events.map(\.what), ["expired \(status), still trying", "expired \(status)"])
      XCTAssertEqual(shell.now, end, accuracy: 4)
    }
  }

  func testOneFragmentThatIsMissingDoesNotStopAFilm() {
    var isMissing = true
    let mpv = FakeMpv(ahead: 30) { now in
      guard now >= 98.5, isMissing else { return .up }
      isMissing = false
      return .status(404)
    }
    let shell = self.shell(mpv)
    shell.run(until: 700)
    XCTAssertEqual(shell.events.map(\.what), ["ended"])
    XCTAssertEqual(shell.loads.count, 1)
    XCTAssertEqual(mpv.lost, [], "it stood before the hole for as long as that is, and nobody helped it over")
  }

  func testASeekWhileTheServerIsAwayIsKept() {
    for (isHasty, endComesFirst) in [(false, false), (false, true), (true, false), (true, true)] {
      for (seek, target) in [(105.0, 300.0), (105, 20), (112, 300), (135, 300), (135, 20)] {
        let name = "hasty \(isHasty), end first \(endComesFirst), at \(seek) to \(target)"
        let mpv = FakeMpv(ahead: 20, isHasty: isHasty, endComesFirst: endComesFirst) {
          (100..<140).contains($0) ? .refusing : .up
        }
        let shell = self.shell(mpv)
        shell.run(until: seek)
        shell.seek(to: target)
        shell.run(until: 148)
        XCTAssertEqual(Double(shell.last.positionMs) / 1000, target, accuracy: 45, name)
        XCTAssertGreaterThanOrEqual(Double(shell.last.positionMs) / 1000, target, name)
        XCTAssertEqual(shell.last.state, .ready, name)
        shell.run(until: 1000)
        XCTAssertEqual(shell.events.map(\.what), ["network, still trying", "ended"], name)
        XCTAssertEqual(shell.problems, [], name)
      }
    }
  }

  func testTwoOutagesDoNotAddUpWhenTheViewerGoesBackBetweenThem() {
    let shell = self.shell(FakeMpv(ahead: 5) { (100..<140).contains($0) || (230..<270).contains($0) ? .refusing : .up })
    shell.run(until: 150)
    shell.seek(to: 20)
    shell.run(until: 2000)
    XCTAssertEqual(shell.events.map(\.what), ["network, still trying", "network, still trying", "ended"])
    XCTAssertEqual(shell.problems, [])
  }

  /// mpv's end waits a moment for the lines behind it, and a seek can come into that moment.
  func testWhoeverGoesBackAtTheVeryEndSeesTheFilmGoOn() {
    let shell = self.shell(FakeMpv { _ in .up })
    shell.run(until: 2)
    shell.seek(to: 590)
    repeat { shell.run(until: shell.now + 0.1) } while shell.last.state != .ready
    repeat { shell.run(until: shell.now + 0.1) } while shell.last.state == .ready
    XCTAssertFalse(shell.isOver)
    let end = shell.now
    shell.seek(to: 412)
    shell.run(until: end + 180)
    XCTAssertEqual(shell.last.state, .ready)
    XCTAssertEqual(shell.loads.count, 2)
    shell.run(until: 1000)
    XCTAssertEqual(shell.events.map(\.what), ["network, still trying", "ended"])
    XCTAssertEqual(shell.events.last?.at ?? 0, end + 189, accuracy: 2)
    XCTAssertEqual(shell.problems, [])
  }

  func testAnHoursPauseDuringAnOutageHasNoEndAndCostsAFewLoadsAndNoTimer() {
    let shell = self.shell(FakeMpv(ahead: 5, isHasty: true) { (100..<4000).contains($0) ? .refusing : .up })
    shell.run(until: 120)
    shell.setPaused(true)
    let (loads, ticks) = (shell.loads.count, shell.ticks)
    shell.run(until: 760)
    XCTAssertEqual(shell.loads.count - loads, 60, accuracy: 4, "a try every ten seconds, for ten minutes")
    XCTAssertLessThan(shell.ticks - ticks, 300, "and no timer between them")
    let rests = shell.ticks
    shell.run(until: 3720)
    XCTAssertEqual(shell.ticks, rests, "nor after them")
    XCTAssertEqual(shell.events.map(\.what), ["network, still trying"])

    let tried = shell.loads.count
    shell.setPaused(false)
    XCTAssertEqual(shell.loads.count, tried + 1, "whoever plays on gets a try at once")
    shell.run(until: 3770)
    XCTAssertEqual(shell.events.count, 1, "whoever comes back has a whole minute")
    shell.run(until: 3800)
    XCTAssertEqual(shell.events.map(\.what), ["network, still trying", "network"])
    XCTAssertEqual(shell.problems, [])
  }

  // MARK: a live HLS stream that stands still for forty seconds

  /// The channel's playlist at each moment, in seconds of the channel.
  private func channel(stands: Range<Double>, catchesUp: Bool) -> (Double) -> Double {
    { now in
      let missed = catchesUp ? 0 : stands.upperBound - stands.lowerBound
      let time = now < stands.lowerBound ? now : now < stands.upperBound ? stands.lowerBound : now - missed
      return 60 + (time / 6).rounded(.down) * 6
    }
  }

  func testAChannelThatStandsStillForFortySecondsGoesOn() {
    for hasDates in [true, false] {
      for staysStuck in [false, true] {
        for catchesUp in [true, false] {
          let name = "dates \(hasDates), stuck \(staysStuck), catches up \(catchesUp)"
          let edge = channel(stands: 60..<100, catchesUp: catchesUp)
          let shell = self.shell(FakeAVPlayer(hasDates: hasDates, staysStuck: staysStuck, edge: edge))
          shell.run(until: 125)
          XCTAssertEqual(shell.last.state, .ready, name)
          XCTAssertTrue(shell.last.playing, name)
          shell.run(until: 397)
          XCTAssertEqual(shell.events.map(\.what), ["network, still trying"], name)
          XCTAssertEqual(shell.problems, [], name)
          XCTAssertLessThan(shell.loads.count, 8, name)
          XCTAssertTrue(shell.last.playing, name)
        }
      }
    }
  }

  /// Its server still hands out the last segments, and each load plays them again. The app hears of each new halt, and
  /// once that it is over.
  func testAChannelThatIsDeadFailsOnce() {
    for hasDates in [true, false] {
      let edge = channel(stands: 60..<100_000, catchesUp: true)
      let shell = self.shell(FakeAVPlayer(hasDates: hasDates, staysStuck: false, edge: edge))
      shell.run(until: 1000)
      let events = shell.events.map(\.what)
      XCTAssertEqual(events.last, "network", "dates \(hasDates)")
      XCTAssertEqual(Set(events.dropLast()), ["network, still trying"], "dates \(hasDates)")
      XCTAssertLessThan(events.count, 8, "dates \(hasDates)")
      XCTAssertLessThan(shell.now, hasDates ? 145 : 300)
      XCTAssertEqual(shell.problems, [])
    }
  }

  /// Its server is back, and takes four seconds for each answer: two for the look before AVPlayer has it, three behind it.
  func testAChannelComesBackFromASlowServer() {
    let edge = channel(stands: 60..<100, catchesUp: true)
    let shell = self.shell(FakeAVPlayer(answers: 4, edge: edge))
    shell.run(until: 397)
    XCTAssertEqual(shell.events.map(\.what), ["network, still trying"])
    XCTAssertEqual(shell.problems, [])
    XCTAssertTrue(shell.last.playing)
  }

  /// It answers AVPlayer, and nobody else. Without the last tries the channel would never come back.
  func testAChannelComesBackFromAServerThatDoesNotAnswerTheLook() {
    // It says no at once, or nothing at all.
    for looksEndAfter in [0.1, 100] {
      let edge = channel(stands: 60..<100, catchesUp: true)
      let shell = self.shell(FakeAVPlayer(looksEndAfter: looksEndAfter, edge: edge))
      shell.run(until: 397)
      XCTAssertEqual(shell.events.map(\.what), ["network, still trying"], "\(looksEndAfter)")
      XCTAssertEqual(shell.problems, [], "\(looksEndAfter)")
      XCTAssertTrue(shell.last.playing, "\(looksEndAfter)")
    }
  }

  // MARK: a dead mirror at the open

  func testADeadMirrorIsLeftAfterOneMoreTry() {
    let engines: [Engine] = [FakeMpv { _ in .refusing }, FakeAVPlayer(isRefused: true) { _ in 60 }]
    for engine in engines {
      let shell = self.shell(engine)
      shell.run(until: 100)
      XCTAssertEqual(shell.events.map(\.what), ["network"])
      XCTAssertEqual(shell.loads.count, 2)
      XCTAssertLessThan(shell.now, 2.5, "the app takes the next mirror")
      XCTAssertEqual(shell.states, [.opening, .failed])
      XCTAssertEqual(shell.problems, [])
    }
  }

  func testAMirrorThatSaysNothingIsLeftAfterHalfAMinute() {
    let engines: [Engine] = [FakeMpv { _ in .mute }, FakeAVPlayer { _ in nil }]
    for engine in engines {
      let shell = self.shell(engine)
      shell.run(until: 100)
      XCTAssertEqual(shell.events.map(\.what), ["network"])
      XCTAssertEqual(shell.now, 30, accuracy: 0.5)
    }
  }

  func testAMirrorThatRefusesIsLeftAtOnce() {
    for (status, what) in [(403, "expired 403"), (404, "network 404")] {
      let shell = self.shell(FakeMpv { _ in .status(status) })
      shell.run(until: 100)
      XCTAssertEqual(shell.events.map(\.what), [what])
      XCTAssertEqual(shell.loads.count, 1)
      XCTAssertLessThan(shell.now, 1)
    }
  }

  func testAMirrorThatIsBackForTheSecondTryPlays() {
    let shell = self.shell(FakeMpv { $0 < 0.5 ? .refusing : .up })
    shell.run(until: 700)
    XCTAssertEqual(shell.events.map(\.what), ["ended"])
    XCTAssertEqual(shell.problems, [])
  }

  // MARK: iOS stops the app without a word

  func testAnHourAwayAtAnyMomentEndsNothing() {
    for away in stride(from: 0.3, to: 170, by: 1.7) {
      let film = self.shell(FakeMpv(ahead: 20) { (100..<140).contains($0) ? .refusing : .up })
      let live = self.shell(FakeAVPlayer(hasDates: true, edge: channel(stands: 60..<100, catchesUp: true)))
      for (name, shell) in [("film", film), ("channel", live)] {
        shell.run(until: away)
        shell.sleep(3600)
        shell.run(until: shell.now + 60)
        XCTAssertFalse(shell.isOver, "\(name), away at \(away): \(shell.events)")
        XCTAssertTrue(shell.last.playing, "\(name), away at \(away)")
        XCTAssertEqual(shell.problems, [], "\(name), away at \(away)")
      }
    }
  }

  // MARK: whatever comes

  private struct Dice {
    var state: UInt64
    mutating func roll(_ range: ClosedRange<Double>) -> Double {
      state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
      return range.lowerBound + Double(state >> 33) / Double(UInt64(1) << 31) * (range.upperBound - range.lowerBound)
    }
  }

  /// Films with short outages of every kind, seeks and pauses. Each one is seen to its end.
  func testShortOutagesNeverEndAFilm() {
    for seed in 1...40 {
      var dice = Dice(state: UInt64(seed))
      var outages: [(Range<Double>, FakeMpv.Server)] = []
      var from = dice.roll(5...60)
      while from < 3000 {
        let until = from + dice.roll(0.1...35)
        outages.append((from..<until, dice.roll(0...1) < 0.7 ? .refusing : .mute))
        from = until + dice.roll(50...150)
      }
      let mpv = FakeMpv(
        ahead: dice.roll(3...90), speed: dice.roll(2...20), isHasty: dice.roll(0...1) < 0.5,
        endComesFirst: dice.roll(0...1) < 0.5
      ) { now in outages.first { $0.0.contains(now) }?.1 ?? .up }
      let shell = self.shell(mpv)
      for _ in 0..<Int(dice.roll(0...6)) {
        shell.run(until: shell.now + dice.roll(1...90))
        dice.roll(0...1) < 0.6 ? shell.seek(to: dice.roll(0...590)) : shell.setPaused(dice.roll(0...1) < 0.5)
      }
      shell.setPaused(false)
      shell.run(until: 5000)
      XCTAssertEqual(shell.events.last?.what, "ended", "\(seed): \(shell.events), at \(shell.last.positionMs)")
      XCTAssertEqual(shell.events.filter { $0.what != "network, still trying" }.count, 1, "\(seed): \(shell.events)")
      XCTAssertEqual(mpv.lost, [], "\(seed)")
      XCTAssertEqual(shell.problems, [], "\(seed)")
      if testRun?.failureCount ?? 0 > 0 { return }
    }
  }

  /// And with outages of any length, and somebody who seeks, pauses and goes away for an hour in the middle of them: it
  /// plays to the end or says that it can't, and never just stands there.
  func testNoFilmStandsStillForGood() {
    for seed in 1...40 {
      var dice = Dice(state: UInt64(seed) &* 977)
      var outages: [(Range<Double>, FakeMpv.Server)] = []
      var from = dice.roll(0...100)
      while from < 3000 {
        let until = from + dice.roll(0.1...150)
        let kinds: [FakeMpv.Server] = [.refusing, .mute, .status(404), .status(503), .status(403)]
        outages.append((from..<until, kinds[Int(dice.roll(0...4.99))]))
        from = until + dice.roll(0...150)
      }
      let mpv = FakeMpv(
        ahead: dice.roll(3...90), speed: dice.roll(1.2...20), isHasty: dice.roll(0...1) < 0.5,
        endComesFirst: dice.roll(0...1) < 0.5
      ) { now in outages.first { $0.0.contains(now) }?.1 ?? .up }
      let shell = self.shell(mpv)
      for _ in 0..<Int(dice.roll(0...8)) {
        shell.run(until: shell.now + dice.roll(0.3...90))
        switch dice.roll(0...1) {
        case ..<0.5: shell.seek(to: dice.roll(0...590))
        case ..<0.9: shell.setPaused(dice.roll(0...1) < 0.5)
        default: shell.sleep(3600)
        }
      }
      shell.setPaused(false)
      shell.run(until: shell.now + 5000)
      XCTAssertTrue(shell.isOver, "\(seed): still \(shell.last.state) at \(shell.last.positionMs)")
      if shell.events.last?.what == "ended" { XCTAssertGreaterThan(shell.last.positionMs, 594_000, "\(seed)") }
      XCTAssertEqual(shell.problems, [], "\(seed)")
      if testRun?.failureCount ?? 0 > 0 { return }
    }
  }

  /// The same for a channel that stands still again and again, and then goes on with or without the time it has lost.
  /// In the end it plays, or it has said that it can't. If it was never away for long, it plays.
  func testNoChannelStandsStillForGood() {
    for seed in 1...40 {
      var dice = Dice(state: UInt64(seed) &* 31)
      let areShort = dice.roll(0...1) < 0.5
      var stands: [(when: Range<Double>, catchesUp: Bool)] = []
      var from = dice.roll(5...100)
      while from < 2000 {
        let until = from + dice.roll(1...(areShort ? 35 : 90))
        stands.append((from..<until, dice.roll(0...1) < 0.5))
        from = until + dice.roll((areShort ? 50 : 0)...150)
      }
      let player = FakeAVPlayer(hasDates: dice.roll(0...1) < 0.5, staysStuck: dice.roll(0...1) < 0.5) { now in
        var time = now
        for stand in stands where stand.when.lowerBound <= now {
          if stand.when.contains(now) || !stand.catchesUp {
            time -= min(now, stand.when.upperBound) - stand.when.lowerBound
          }
        }
        return 60 + (time / 6).rounded(.down) * 6
      }
      let shell = self.shell(player)
      for _ in 0..<Int(dice.roll(0...8)) {
        shell.run(until: shell.now + dice.roll(0.3...90))
        switch dice.roll(0...1) {
        case ..<0.3: shell.seek(to: Double(shell.last.positionMs) / 1000 - dice.roll(0...40))
        case ..<0.9: shell.setPaused(dice.roll(0...1) < 0.5)
        default: shell.sleep(3600)
        }
      }
      shell.setPaused(false)
      shell.run(until: max(shell.now, 2000) + 200)
      XCTAssertTrue(shell.last.playing || shell.isOver && !areShort, "\(seed): \(shell.events), \(shell.last.state)")
      XCTAssertNotEqual(shell.events.last?.what, "ended", "\(seed)")
      XCTAssertEqual(shell.problems, [], "\(seed)")
      if testRun?.failureCount ?? 0 > 0 { return }
    }
  }
}

/// The same stories, with `MpvBackend` itself in place of the model wherever the engine is mpv.
@MainActor
final class MpvBackendStoriesTests: RecoveryStoriesTests {
  fileprivate override func shell(_ engine: Engine) -> Shell {
    if let mpv = engine as? FakeMpv { Shell(mpv, FakeMpvPort.self) } else { super.shell(engine) }
  }

  /// It keeps the film at its end, so nothing has to be loaded again.
  override func testWhoeverGoesBackAtTheVeryEndSeesTheFilmGoOn() {
    let shell = shell(FakeMpv { _ in .up })
    shell.run(until: 2)
    shell.seek(to: 590)
    repeat { shell.run(until: shell.now + 0.1) } while shell.last.positionMs < 600_000
    XCTAssertFalse(shell.isOver)
    let end = shell.now
    shell.seek(to: 412)
    shell.run(until: end + 180)
    XCTAssertEqual(shell.last.state, .ready)
    shell.run(until: 1000)
    XCTAssertEqual(shell.loads.count, 1)
    XCTAssertEqual(shell.events.map(\.what), ["ended"])
    XCTAssertEqual(shell.events.last?.at ?? 0, end + 189, accuracy: 2)
    XCTAssertEqual(shell.problems, [])
  }
}

// MARK: - the shell

/// What an engine says at one tick. Raw: every load begins at 0:00, without a length, without seeks and bytes.
private struct Word {
  var phase = StateMapper.Phase.loading
  var position = 0.0
  var bufferEnd = 0.0
  var duration = 0.0
  var window: ClosedRange<Double>?
  var date: Double?
  var segment: Double?
  var bytes: Int64 = 0
  var isIdle = false
  var isAsking = false
  var news: [News] = []
}

private enum News {
  case loaded, picture, landed
  case line(prefix: String, text: String, bufferEnd: Double)
  case ended(error: Int?)
  case failed(FailureMapper.Finding)
}

private protocol Engine: AnyObject {
  var route: SkyRoute { get }
  var isPaused: Bool { get set }
  func load(at place: Double, now: Double)
  /// An engine runs on while nobody looks. So it comes up to now before it is told anything.
  func run(to now: Double)
  /// In the engine's own time. Nil: to the live edge.
  func seek(to place: Double?, now: Double)
  /// The app was stopped: no time has passed for the engine, but its connections are dead.
  func wake(now: Double)
  func say(_ now: Double) -> Word
}

/// What puts an engine behind `PlayerBackend`.
@MainActor
private protocol Mounting: AnyObject {
  init(_ engine: Engine, _ clock: HandClock)
  var backend: any PlayerBackend { get }
  /// When they began.
  var loads: [Double] { get }
  func sleep(_ seconds: Double)
}

/// The real backend, with the fake mpv behind its port.
@MainActor
private final class FakeMpvPort: MpvPort, Mounting {
  var onNews: (@MainActor () -> Void)?
  private(set) var backend: any PlayerBackend
  private(set) var loads: [Double] = []
  private let mpv: FakeMpv
  private let clock: HandClock
  private var words: [MpvWord] = []
  private var film: Int64 = 0
  /// As the mailbox counts them, for a film of 25 a second.
  private var pictures = 0
  private var place = 0.0

  init(_ engine: Engine, _ clock: HandClock) {
    mpv = engine as! FakeMpv
    mpv.keepsFilm = true
    self.clock = clock
    // It is made with its port, and this is the port.
    backend = StoryBackend(engine, clock)
    backend = MpvBackend(port: self, stage: ScriptedStage(), subtitles: ScriptedFiles(), system: clock)
  }

  /// The real one calls. This one has to be asked.
  func listen() -> MpvNews {
    let word = mpv.say(clock.now)
    for news in word.news {
      switch news {
      case .loaded: words.append(.loaded)
      case .picture, .landed: words.append(.shows)
      case .line(let prefix, let text, let end):
        words.append(.line(prefix: prefix, level: "warn", text: text + "\n", bufferEnd: end))
      case .ended(let error): words += [.ended(film, error: error), .idle]
      case .failed: break
      }
    }
    if word.position != place { pictures += max(1, Int((word.position - place) * 25)) }
    place = word.position
    if words.contains(.shows) { pictures = 3 }
    var values: [String: MpvValue] = [
      "pause": .flag(mpv.isPaused), "core-idle": .flag(word.phase != .playing), "idle-active": .flag(!mpv.hasFilm),
    ]
    if word.duration > 0 {
      values["paused-for-cache"] = .flag(word.phase == .rebuffering && !mpv.isAtEnd)
      values["seeking"] = .flag(word.phase == .seeking)
      values["eof-reached"] = .flag(mpv.isAtEnd)
      values["seekable"] = .flag(true)
      values["time-pos"] = .number(word.position)
      values["duration"] = .number(word.duration)
      values["demuxer-cache-state"] = .map([
        "cache-end": .number(word.bufferEnd), "idle": .flag(word.isIdle), "eof": .flag(mpv.hasAll),
        "total-bytes": .number(Double(word.bytes)),
      ])
    }
    defer { words = [] }
    return MpvNews(words: words, values: values, pictures: pictures)
  }

  func send(_ command: [String], options: [String: String], number: Int) {
    mpv.run(to: clock.now)
    switch command[0] {
    case "loadfile":
      film += 1
      loads.append(clock.now)
      mpv.isPaused = options["pause"] == "yes"
      mpv.load(at: Double(options["start"] ?? "0") ?? 0, now: clock.now)
      words += [.answered(number, error: nil, film: film), .started(film)]
    case "seek":
      guard mpv.hasFilm else { return words.append(.answered(number, error: -12, film: nil)) }
      words += [.answered(number, error: nil, film: nil), .seeks]
      mpv.seek(to: Double(command[1]), now: clock.now)
    default:
      if mpv.hasFilm { words += [.ended(film, error: nil), .idle] }
      mpv.letGo()
      words.append(.answered(number, error: nil, film: nil))
    }
  }

  func set(_ property: String, to value: String) {
    mpv.run(to: clock.now)
    if property == "pause" { mpv.isPaused = value == "yes" }
  }

  func ask(_ property: String, number: Int) { words.append(.answered(number, error: nil, film: nil)) }

  func sleep(_ seconds: Double) {
    mpv.run(to: clock.now)
    clock.sleep(seconds)
    mpv.wake(now: clock.now)
  }
}

/// What the backends of the shell build around the real engines, in small.
@MainActor
private final class StoryBackend: PlayerBackend, Mounting {
  weak var delegate: (any PlayerBackendDelegate)?
  var backend: any PlayerBackend { self }
  private(set) var loads: [Double] = []

  private let engine: Engine
  private let clock: HandClock
  private var breaks = MpvBreak()
  private var timeline = LiveTimeline()
  private var isLive: Bool { engine.route != .mpv }

  private var word = Word()
  private var pictureIsUp = false
  /// It has ended or failed. What it says of itself from now on is wrong: mpv's clock gives the length.
  private var isOut = true
  private var seek: Int?

  init(_ engine: Engine, _ clock: HandClock) {
    self.engine = engine
    self.clock = clock
  }

  func load(_ load: SkyLoad) {
    loads.append(clock.now)
    breaks.loadBegan()
    timeline.itemChanged()
    (word, pictureIsUp, isOut, seek) = (Word(), false, false, nil)
    engine.isPaused = !load.request.autoPlay
    (engine as? FakeAVPlayer)?.looksFor = load.hasPlayed && load.timeToAsk >= 1 ? min(15, load.timeToAsk) : nil
    engine.load(at: Double(load.request.startMs ?? 0) / 1000, now: clock.now)
  }

  func stop(forNext: Bool, then done: @escaping @MainActor () -> Void) {
    isOut = true
    done()
  }

  func reading() -> BackendReading {
    listen()
    let place = isLive ? timeline.position(of: word.position) : breaks.trusted(word.position)
    let offset = isLive ? timeline.position(of: 0) : 0
    let window = isLive && word.window != nil ? timeline.window : word.window
    let snapshot = SkySnapshot(
      paused: engine.isPaused, positionMs: ms(place), durationMs: ms(word.duration),
      bufferedMs: ms(word.bufferEnd + offset), isSeekable: word.duration > 0 || word.window != nil, isLive: isLive,
      route: word.phase == .loading ? nil : engine.route,
      seekableStartMs: window.map { ms($0.lowerBound) }, seekableEndMs: window.map { ms($0.upperBound) })
    var reading = BackendReading(
      snapshot: snapshot, phase: isOut ? .rebuffering : word.phase, pictureIsUp: pictureIsUp, bytes: word.bytes,
      targetDuration: word.segment, readerIsIdle: word.isIdle, hasPlaylist: true)
    reading.isAsking = word.isAsking
    return reading
  }

  /// The real ones call back. These have to be asked.
  private func listen() {
    let new = engine.say(clock.now)
    if let window = new.window {
      timeline.see(time: new.position, window: window, date: new.date, now: clock.now)
    }
    for news in new.news {
      switch news {
      case .loaded: delegate?.backendDidLoad(self)
      case .picture:
        pictureIsUp = true
        delegate?.backendDidChange(self)
      case .landed:
        if let seek { delegate?.backend(self, didEndSeek: seek) }
        seek = nil
      case .line(let prefix, let text, let end):
        breaks.line(prefix: prefix, level: "warn", text: text + "\n", bufferEnd: end, now: clock.now)
      case .ended(let error):
        isOut = true
        breaks.ended(error: error, now: clock.now)
      case .failed(let finding):
        isOut = true
        delegate?.backend(self, didFail: finding)
      }
    }
    if !isOut { word = new }
  }

  func look(at reading: SkyReading, now: Double) {
    guard !isLive else { return }
    switch breaks.look(at: reading, now: now) {
    case .nothing: break
    case .skip(let place): engine.seek(to: place, now: now)
    case .failed(let finding): delegate?.backend(self, didFail: finding)
    case .over(let place, let why): delegate?.backend(self, didEndAt: place, why: why)
    }
  }

  func seek(toMs position: Int64, keyframe: Bool, number: Int) {
    let place = Double(position) / 1000
    breaks.seek(to: place)
    seek(to: isLive ? timeline.itemTime(of: place) : place, number)
  }

  func seekToLiveEdge(number: Int) { seek(to: nil, number) }

  private func seek(to place: Double?, _ number: Int) {
    engine.run(to: clock.now)
    seek = number
    engine.seek(to: place, now: clock.now)
  }

  func play() { setPaused(false) }
  func pause() { setPaused(true) }
  private func setPaused(_ paused: Bool) {
    engine.run(to: clock.now)
    engine.isPaused = paused
  }

  func sleep(_ seconds: Double) {
    engine.run(to: clock.now)
    clock.sleep(seconds)
    engine.wake(now: clock.now)
  }

  private func ms(_ seconds: Double) -> Int64 { Int64((seconds * 1000).rounded()) }

  // Nothing of this belongs to these stories.
  func attach(to surface: (any PlayerSurface)?) {}
  func preload(_ source: SkySource, budget: SkyBudget) {}
  func setOutOfSight(_ isOutOfSight: Bool) {}
  func show(_ card: SkyCard) {}
  func setScrubbing(_ active: Bool) {}
  func frameStep(backward: Bool) {}
  func apply(_ settings: SkySettings) {}
  func selectTrack(_ type: SkyTrackType, id: String) {}
  func selectSecondarySubtitle(id: String?) {}
  func addSubtitle(_ subtitle: SkySubtitle, then answer: @escaping @MainActor (Bool) -> Void) { answer(false) }
  func soundIsLost() {}
  func memoryIsShort() {}
  func seekPreview(atMs position: Int64, maxWidth: Int, then answer: @escaping @MainActor (Data?) -> Void) {
    answer(nil)
  }
  func enterPictureInPicture(then answer: @escaping @MainActor (Bool) -> Void) { answer(false) }
  func callPictureInPictureOff() {}
  func stats() -> SkyStats { SkyStats() }
  func still() -> (any PictureStill)? { nil }
}

/// One film or one channel, from its `open` on, and what Dart hears of it.
@MainActor
private final class Shell: BackendFactory {
  private(set) var last = SkySnapshot.idle
  private(set) var states: [SkyPlaybackState] = []
  private(set) var events: [(at: Double, what: String)] = []

  private let clock = HandClock(now: 0)
  private let outbox: RecordingOutbox
  private let engine: Engine
  private let mounting: any Mounting
  private lazy var registry = PlayerRegistry(
    platform: .macOS, facts: .planned, factory: self, outbox: outbox, system: clock)
  private lazy var player = registry.player(registry.create())!
  private var heard = 0
  private var seekId: Int64 = 0

  private var own: [String] = []
  private var hasBeenReady = false
  /// The viewer has sought, and nothing has been `ready` since. The place may be anywhere then.
  private var isSought = false
  /// Since when the app waits: it was told that the engine tries again, and somebody wants to see the film.
  private var promisedAt: Double?

  init(_ engine: Engine, _ kind: any Mounting.Type) {
    self.engine = engine
    outbox = RecordingOutbox(clock)
    mounting = kind.init(engine, clock)
    outbox.didOpen(1, by: player.id)
    player.open(engine.route == .mpv ? .dash() : .hls(), openId: 1)
    listen()
  }

  func aether() -> (any PlayerBackend)? { engine.route == .mpv ? nil : mounting.backend }
  func mpv() -> (any PlayerBackend)? { engine.route == .mpv ? mounting.backend : nil }

  var now: Double { clock.now }
  var ticks: Int { clock.rings }
  var loads: [Double] { mounting.loads }
  var isOver: Bool { last.state == .ended || last.state == .failed }
  /// What nobody may ever see.
  var problems: [String] { own + outbox.problems() }

  func run(until end: Double) {
    while !isOver, now < end {
      clock.runToNextAlarm(before: end)
      listen()
      if isOver { return }
      if clock.alarms == 0, !last.paused { own.append("no timer at \(now), and somebody waits") }
      if let promisedAt, !last.paused, now - promisedAt > 61 { own.append("no word since \(promisedAt) at \(now)") }
    }
  }

  func sleep(_ seconds: Double) {
    mounting.sleep(seconds)
    if promisedAt != nil { promisedAt = now }
  }

  func seek(to place: Double) {
    guard last.isSeekable else { return }
    seekId += 1
    isSought = true
    player.seek(toMs: Int64((place * 1000).rounded()), keyframe: false, seekId: seekId)
    listen()
  }

  func setPaused(_ paused: Bool) {
    if paused { player.pause() } else { player.play() }
    if promisedAt != nil { promisedAt = now }
    listen()
  }

  private func listen() {
    for entry in outbox.all[heard...] {
      switch entry.message {
      case .snapshot(let snapshot): see(snapshot, entry.at)
      case .event(.failed(let failure)):
        let name = failure.kind.rawValue + (failure.httpStatus.map { " \($0)" } ?? "")
        events.append((entry.at, failure.recoverable ? "\(name), still trying" : name))
        promisedAt = failure.recoverable ? entry.at : nil
      case .event: break
      }
    }
    heard = outbox.all.count
  }

  private func see(_ snapshot: SkySnapshot, _ at: Double) {
    let before = last
    last = snapshot
    if states.last != snapshot.state { states.append(snapshot.state) }
    if snapshot.playing, snapshot.positionMs != before.positionMs { promisedAt = nil }
    if snapshot.state == .ended {
      events.append((at, "ended"))
      promisedAt = nil
    }
    if hasBeenReady, !isSought, snapshot.positionMs < before.positionMs {
      own.append("back from \(before.positionMs) to \(snapshot.positionMs) at \(at)")
    }
    if snapshot.state == .ready { (hasBeenReady, isSought) = (true, false) }
  }
}

// MARK: - the engines

/// mpv with a DASH film of ten minutes in fragments of four seconds, and a server that comes and goes.
private final class FakeMpv: Engine {
  enum Server {
    case up, refusing, mute
    case status(Int)
  }

  let route = SkyRoute.mpv
  var isPaused = false
  /// `keep-open`: at its end it keeps the film, and a seek takes it on from there.
  var keepsFilm = false
  private(set) var isAtEnd = false
  /// Parts of the film that it jumped over. In steady play somebody looks once a second, so a shorter one may go by.
  private(set) var lost: [ClosedRange<Double>] = []

  private let length = 600.0
  private let ahead: Double
  private let speed: Double
  /// It passes over all the rest at once. Else it tries for four seconds, and then leaves out a fragment a second.
  private let isHasty: Bool
  /// mpv hands over its events before its lines, whichever came first.
  private let endComesFirst: Bool
  private let server: (Double) -> Server

  private enum Life { case gone, opening, open }
  private var life = Life.gone
  private var clock = 0.0
  private var loadedAt = 0.0
  private var position = 0.0
  /// What it holds, with the holes between.
  private var held: [ClosedRange<Double>] = []
  /// Where the reader reads next.
  private var next = 0.0
  private var bytes = 0.0
  private var isDead = false
  private var troubleSince: Double?
  private var said = 0
  private var hasPicture = false
  private var isSeeking = false
  private var isWaiting = false
  private var standsSince: Double?
  private var lines: [News] = []
  private var events: [News] = []

  init(
    ahead: Double = 30, speed: Double = 10, isHasty: Bool = false, endComesFirst: Bool = false,
    server: @escaping (Double) -> Server
  ) {
    self.ahead = ahead
    self.speed = speed
    self.isHasty = isHasty
    self.endComesFirst = endComesFirst
    self.server = server
  }

  private var bufferEnd: Double { held.last?.upperBound ?? position }
  var hasAll: Bool { next >= length }
  var hasFilm: Bool { life != .gone }
  func letGo() { life = .gone }

  func load(at place: Double, now: Double) {
    // What lies behind the new start is shown after all.
    lost.removeAll { $0.lowerBound >= place - 0.01 }
    life = .opening
    isAtEnd = false
    clock = now
    loadedAt = now
    position = place
    held = []
    next = place
    bytes = 0
    isDead = false
    troubleSince = nil
    hasPicture = false
    isSeeking = false
    isWaiting = false
    standsSince = nil
    lines = []
    events = []
  }

  func wake(now: Double) {
    clock = now
    isDead = life != .gone
  }

  func seek(to place: Double?, now: Double) {
    guard let place, life == .open else { return }
    isAtEnd = false
    standsSince = nil
    if let range = held.first(where: { place < $0.upperBound }), range.lowerBound <= place || held.first != range {
      position = max(place, range.lowerBound)
      events.append(.landed)
      return
    }
    // What was under way still tells of the old place.
    if troubleSince != nil { write("ffmpeg/demuxer", "dash: Failed to open fragment of playlist") }
    position = place
    held = []
    next = place
    troubleSince = nil
    isSeeking = true
  }

  func run(to now: Double) {
    while clock + 0.05 <= now {
      clock += 0.05
      step(0.05)
    }
  }

  func say(_ now: Double) -> Word {
    run(to: now)
    var word = Word()
    word.phase = StateMapper.phase(
      .init(
        isLoaded: life == .open, isSeeking: isSeeking, isWaitingForData: isWaiting, isPaused: isPaused,
        isCoreIdle: isPaused || isWaiting || !hasPicture))
    if life == .open {
      word.position = isAtEnd ? length : position
      word.bufferEnd = bufferEnd
      word.duration = length
      word.bytes = Int64(bytes)
      word.isIdle = hasAll || bufferEnd >= position + ahead
    } else if life == .gone {
      word.position = length
    }
    if endComesFirst, events.contains(where: { if case .ended = $0 { true } else { false } }) {
      word.news = events
    } else {
      word.news = lines + events
      lines = []
    }
    events = []
    return word
  }

  private func write(_ prefix: String, _ text: String) {
    lines.append(.line(prefix: prefix, text: text, bufferEnd: bufferEnd))
  }

  private func end(error: Int?) {
    life = .gone
    events.append(.ended(error: error))
  }

  private func step(_ seconds: Double) {
    switch life {
    case .gone: break
    case .opening: open()
    case .open:
      guard !isAtEnd else { return }
      read(seconds)
      play(seconds)
    }
  }

  private func open() {
    guard !isDead, clock - loadedAt >= 0.1 else { return }
    switch server(clock) {
    case .mute: isDead = true
    case .refusing:
      write("ffmpeg", "tcp: Connection to tcp://film.example:80 failed: Connection refused")
      end(error: -13)
    case .status(let status):
      write("ffmpeg", "http: HTTP error \(status) No")
      end(error: -13)
    case .up:
      guard clock - loadedAt >= 0.3 else { return }
      life = .open
      events.append(.loaded)
    }
  }

  private func read(_ seconds: Double) {
    guard !isDead, !hasAll, bufferEnd < position + ahead else { return }
    switch server(clock) {
    case .mute: isDead = true
    case .up:
      troubleSince = nil
      let end = min(next + speed * seconds, length)
      if let range = held.last, range.upperBound == next {
        held[held.count - 1] = range.lowerBound...end
      } else {
        held.append(next...end)
      }
      next = end
      bytes += speed * seconds * 100_000
    case .status(let status):
      write("ffmpeg", "http: HTTP error \(status) No")
      leaveOut()
    case .refusing: isHasty ? skipTheRest() : struggle()
    }
  }

  private func leaveOut() {
    write("ffmpeg/demuxer", "dash: Failed to open fragment of playlist")
    next = min(((next + 0.001) / 4).rounded(.down) * 4 + 4, length)
  }

  private func skipTheRest() {
    write("ffmpeg", "http: Will reconnect at 507904 in 0 second(s), error=Connection reset by peer.")
    while !hasAll { leaveOut() }
  }

  /// As a real one did it for ten seconds.
  private func struggle() {
    guard let since = troubleSince else {
      troubleSince = clock
      said = 0
      write("ffmpeg", "http: Will reconnect at 507904 in 0 second(s), error=Connection reset by peer.")
      write("ffmpeg", "tcp: Connection to tcp://127.0.0.1:52096 failed: Connection refused")
      return write("ffmpeg", "http: Will reconnect at 507904 in 0 second(s).")
    }
    let passed = clock - since
    if said == 0, passed >= 1 {
      said = 1
      write("ffmpeg", "http: Stream ends prematurely at 507904, should be 3143905")
      write("ffmpeg", "http: Will reconnect at 507904 in 1 second(s), error=Input/output error.")
    } else if said == 1, passed >= 3 {
      said = 2
      write("ffmpeg", "http: Stream ends prematurely at 507904, should be 3143905")
      write("ffmpeg/demuxer", "dash: Packet corrupt (stream = 0, dts = 1702500).")
      write("ffmpeg/demuxer", "mov,mp4,m4a,3gp,3g2,mj2: stream 0, offset 0x7fac9: partial file")
      next = min(((next + 0.001) / 4).rounded(.down) * 4 + 4, length)
    } else if said >= 2, passed >= Double(said) + 2 {
      said += 1
      write("ffmpeg", "tcp: Connection to tcp://127.0.0.1:52096 failed: Connection refused")
      leaveOut()
    }
  }

  private func play(_ seconds: Double) {
    let range = held.first { $0.lowerBound <= position + 0.001 && position < $0.upperBound }
    let inHand = (range?.upperBound ?? position) - position
    if isSeeking || !hasPicture || isWaiting {
      guard inHand >= 1 || hasAll, inHand > 0 || held.isEmpty else { return stand() }
      if held.isEmpty { return hasAll ? finish() : () }
      isWaiting = false
      if isSeeking { events.append(.landed) }
      isSeeking = false
      if !hasPicture { events.append(.picture) }
      hasPicture = true
    }
    guard !isPaused else { return }
    if inHand > seconds { position += seconds } else { stand() }
  }

  /// At the end of what it holds: before a hole, before data that is to come, or at what it takes for the end.
  private func stand() {
    if let range = held.first(where: { $0.upperBound > position && $0.lowerBound > position + 0.001 }) {
      let since = standsSince ?? clock
      standsSince = since
      guard clock - since >= min(range.lowerBound - position, 30) else { return }
      if range.lowerBound - position > 1 { lost.append(position...range.lowerBound) }
      position = range.lowerBound
      standsSince = nil
    } else if hasAll {
      if !isPaused { finish() }
    } else if hasPicture {
      isWaiting = true
    }
  }

  /// Its clock says the length then, wherever the picture was.
  private func finish() {
    if isSeeking { events.append(.landed) }
    guard keepsFilm else { return end(error: nil) }
    (isAtEnd, isSeeking) = (true, false)
  }
}

/// AVPlayer on a channel's own playlist: segments of six seconds, a window of a minute that ends two segments before
/// the last one, and a clock for each item.
private final class FakeAVPlayer: Engine {
  let route = SkyRoute.aetherBypass
  var isPaused = false

  private let hasDates: Bool
  /// Once it has stood still for a few seconds it never goes on by itself.
  private let staysStuck: Bool
  private let isRefused: Bool
  /// So long its server takes for each answer.
  private let answers: Double
  /// So soon it refuses whoever asks before AVPlayer. Nil: it answers.
  private let looksEndAfter: Double?
  /// So long the server may be asked before AVPlayer has the next load. Nil: nobody asks.
  var looksFor: Double?
  /// How much of the channel there is, in seconds of the channel. Nil: the server says nothing.
  private let edge: (Double) -> Double?

  private var clock = 0.0
  private var loadedAt: Double?
  private var isOpen = false
  /// Where the item's clock began, in seconds of the channel.
  private var zero = 0.0
  private var position = 0.0
  private var bufferEnd = 0.0
  private var bytes = 0.0
  private var waitsSince: Double?
  private var news: [News] = []

  init(
    hasDates: Bool = true, staysStuck: Bool = false, isRefused: Bool = false, answers: Double = 0,
    looksEndAfter: Double? = nil, edge: @escaping (Double) -> Double?
  ) {
    self.hasDates = hasDates
    self.staysStuck = staysStuck
    self.isRefused = isRefused
    self.answers = answers
    self.looksEndAfter = looksEndAfter
    self.edge = edge
  }

  func load(at place: Double, now: Double) {
    clock = now
    loadedAt = now
    isOpen = false
    position = 0
    bufferEnd = 0
    bytes = 0
    waitsSince = nil
    news = []
  }

  func wake(now: Double) { clock = now }

  func seek(to place: Double?, now: Double) {
    guard isOpen, let edge = edge(now) else { return }
    position = min(max(place ?? edge - 12 - zero, edge - 60 - zero), edge - zero)
    bufferEnd = edge - zero
    waitsSince = nil
    news.append(.landed)
  }

  func run(to now: Double) {
    while clock + 0.05 <= now {
      clock += 0.05
      step(0.05)
    }
  }

  func say(_ now: Double) -> Word {
    run(to: now)
    var word = Word()
    word.news = news
    news = []
    word.isAsking = loadedAt.map { looksFor != nil && clock - $0 < looksEndAfter ?? 2 * answers } ?? false
    guard isOpen, let edge = edge(clock) else { return word }
    word.phase = isPaused ? .paused : waitsSince == nil ? .playing : .rebuffering
    word.position = position
    word.bufferEnd = bufferEnd
    word.window = edge - 60 - zero...edge - 12 - zero
    word.date = hasDates ? 1_800_000_000 + zero + position : nil
    word.segment = 6
    word.bytes = Int64(bytes)
    return word
  }

  private func step(_ seconds: Double) {
    guard let loadedAt else { return }
    let ends = isRefused ? 0.1 : looksFor.flatMap { time in looksEndAfter.map { min(time, $0) } }
    if let ends, clock - loadedAt >= ends {
      self.loadedAt = nil
      return news.append(.failed(FailureMapper.thrown(URLError(.cannotConnectToHost))!))
    }
    // Nobody else has the source as long as it is asked.
    if looksFor != nil, looksEndAfter != nil { return }
    guard let edge = edge(clock) else { return }
    if !isOpen {
      guard clock - loadedAt >= 0.5 + (looksFor == nil ? 3 : 5) * answers else { return }
      isOpen = true
      zero = edge - 60
      position = 42
      news += [.loaded, .picture]
    }
    // What has left the playlist before it was fetched is a gap, and the buffer doesn't grow over one.
    if edge - zero > bufferEnd, edge - 60 - zero <= bufferEnd {
      bytes += (edge - zero - bufferEnd) * 100_000
      bufferEnd = edge - zero
    }
    guard !isPaused else { return }
    if let since = waitsSince {
      guard bufferEnd - position >= 2, !staysStuck || clock - since < 3 else { return }
      waitsSince = nil
    }
    if position + seconds <= bufferEnd { position += seconds } else { waitsSince = clock }
  }
}
