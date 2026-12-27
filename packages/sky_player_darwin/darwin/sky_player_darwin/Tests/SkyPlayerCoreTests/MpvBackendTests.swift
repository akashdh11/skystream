import XCTest

@testable import SkyPlayerCore

/// Every order in which mpv may say what it says.
@MainActor
final class MpvBackendTests: XCTestCase {
  // MARK: the picture

  func testTheFirstFilmOfTheAppShowsItsPicture() {
    let mpv = MpvRig()
    mpv.load(.dash())
    mpv.port.takes()
    mpv.port.starts()
    mpv.port.opens()
    XCTAssertEqual(mpv.stage.asked, [], "there is nothing to see yet")
    mpv.port.shows(at: 0)
    XCTAssertEqual(mpv.stage.asked, ["show"])
  }

  /// With nothing to play, mpv empties the layer and takes its clock away. On macOS 27 that may not happen to one that
  /// shows.
  func testAPictureIsHiddenBeforeMpvTakesItsScreenDown() {
    let mpv = MpvRig()
    mpv.play(.dash(), at: 70)
    // Behind a loss there is no stop, and the last picture stays up.
    mpv.load(.dash(start: 70_000))
    mpv.port.takes()
    mpv.port.say(.ended(1, error: nil))
    mpv.port.starts()
    XCTAssertEqual(mpv.stage.asked, ["show"], "between two films it isn't black")
    var asked: [String] = []
    mpv.port.onGoOn = { [unowned mpv] in asked = mpv.stage.asked }
    mpv.port.say(.ended(2, error: -13), .waits)
    XCTAssertEqual(asked, ["show", "hide"])
    mpv.port.say(.idle)
    mpv.play(.dash(), at: 70)
    XCTAssertEqual(mpv.stage.asked, ["show", "hide", "show"])
  }

  /// The app opens the film again, and by then mpv shows nothing any more.
  func testAFilmThatBreaksLeavesItsLastPicture() {
    final class Still: PictureStill {}
    let mpv = MpvRig()
    XCTAssertNil(mpv.backend.still())
    mpv.play(.dash(), at: 70)
    let (playing, last) = (Still(), Still())
    mpv.stage.picture = playing
    XCTAssertTrue(mpv.backend.still() === playing)
    mpv.stage.picture = last
    mpv.port.say(.ended(1, error: -13), .waits)
    mpv.stage.picture = nil
    XCTAssertTrue(mpv.backend.still() === last)
    mpv.port.say(.idle)
    mpv.load(.dash(start: 70_000))
    XCTAssertNil(mpv.backend.still())
  }

  /// Why it broke, mpv says when its screen has long gone. The player has to have the picture by then.
  func testThePlayerGetsThePictureBeforeItGoes() {
    final class Still: PictureStill {}
    let (mpv, last) = (MpvRig(), Still())
    mpv.play(.dash(), at: 70)
    mpv.stage.picture = last
    var asked: [[String]] = []
    mpv.onLoss { [unowned mpv] in
      XCTAssertTrue($0 === last)
      asked.append(mpv.stage.asked)
    }
    mpv.port.say(.waits)
    XCTAssertEqual(asked, [["show"]])
    XCTAssertEqual(mpv.stage.asked, ["show", "hide"])
    XCTAssertFalse(mpv.backend.reading().pictureIsUp)
    mpv.port.say(.ended(1, error: -13), .waits, .idle)
    XCTAssertEqual(asked.count, 1)

    // Of a film that is stopped, or that another one follows, it says nothing.
    mpv.play(.dash(), at: 70)
    mpv.load(.dash())
    mpv.port.say(.waits)
    mpv.port.takes()
    mpv.port.starts()
    mpv.port.shows(at: 0)
    mpv.backend.stop(forNext: false) {}
    mpv.port.say(.waits)
    XCTAssertEqual(asked.count, 1)
  }

  /// It would stand still for good, and with it every film to come.
  func testMpvNeverWaitsInVain() {
    let mpv = MpvRig()
    func goesOn(_ when: String, line: UInt = #line) {
      mpv.port.forget()
      mpv.port.say(.ended(mpv.port.film, error: -13), .waits)
      XCTAssertEqual(mpv.port.asked.filter { $0 == "go on" }.count, 1, when, line: line)
    }
    mpv.play(.dash())
    goesOn("the film plays")
    goesOn("it has failed already")
    mpv.play(.dash())
    mpv.load(.dash())
    goesOn("the next one is on its way")
    mpv.port.takes()
    mpv.port.starts()
    mpv.backend.stop(forNext: false) {}
    goesOn("it is stopped")
    mpv.stage.isReadyAtOnce = false
    mpv.load(.dash())
    goesOn("the next one waits for the sound")
  }

  // MARK: loads

  func testALoadTakesAllThatBelongsToItsSourceAlong() {
    let mpv = MpvRig()
    let request = SkyOpenRequest.film(
      "main.mpd", type: .dash, headers: ["Referer": "https://a.example/"], start: 12_000)
    mpv.load(request)
    XCTAssertEqual(mpv.port.asked, ["loadfile"], "and nothing is set that would stay behind")
    let plan = MpvBufferPlan(request.budget, isDash: true, isLive: false)
    let options = MpvOptions(request, headers: request.source.headers).values.merging(plan.options) { $1 }
      .merging(MpvOptions.asking(for: request.source, hasPlayed: false)) { $1 }
    XCTAssertEqual(mpv.port.loads[0].command, ["loadfile", "https://films.example/main.mpd", "replace", "-1"])
    XCTAssertEqual(mpv.port.loads[0].options, options)
    XCTAssertEqual(options["start"], "12.000")
    XCTAssertNotNil(options["http-header-fields"])
  }

  /// mpv would play the next film into the output of the one before.
  func testAfterTheSoundServiceTheNextFilmGetsANewOutput() {
    let mpv = MpvRig()
    mpv.play(.dash(), at: 50)
    mpv.port.forget()
    mpv.backend.soundIsLost()
    XCTAssertEqual(mpv.port.asked, [], "not before the system has given us the sound")
    mpv.load(.dash())
    XCTAssertEqual(mpv.port.asked, ["ao-reload", "loadfile"])
    mpv.port.forget()
    mpv.load(.dash())
    XCTAssertEqual(mpv.port.asked, ["loadfile"], "once")
  }

  func testAFilmIsLoadedOnceItsLengthIsKnown() {
    let mpv = MpvRig()
    mpv.load(.dash(start: 12_000))
    XCTAssertEqual(mpv.backend.reading().phase, .loading)
    XCTAssertEqual(mpv.backend.reading().snapshot.route, .mpv, "from the first look on")
    mpv.port.takes()
    mpv.port.starts()
    mpv.port.say(.loaded)
    XCTAssertEqual(mpv.told, [], "its values may come a moment later")
    mpv.port.opens()
    XCTAssertEqual(mpv.told, ["loaded"])
    XCTAssertEqual(mpv.reading?.snapshot.durationMs, 600_000)
    XCTAssertEqual(mpv.reading?.snapshot.isSeekable, true)
    XCTAssertEqual(mpv.reading?.pictureIsUp, false)
    XCTAssertEqual(mpv.reading?.phase, .seeking)
    mpv.port.shows(at: 12)
    XCTAssertEqual(mpv.reading?.pictureIsUp, true)
    XCTAssertEqual(mpv.reading?.phase, .playing)
    XCTAssertEqual(mpv.reading?.snapshot.positionMs, 12_000)
    XCTAssertEqual(mpv.reading?.snapshot.bufferedMs, 42_000)
    XCTAssertEqual(mpv.reading?.bytes, 1000)
    XCTAssertEqual(mpv.reading?.hasPlaylist, true)
    XCTAssertEqual(mpv.told, ["loaded"], "the rest are mere changes")
  }

  /// It would begin at its start all the same.
  func testAFilmThatComesOnlyFromItsStartHasFailedWhereAnotherPlaceWasAskedFor() throws {
    for (request, hint, isRefused) in [
      (.film(start: 300_000), nil, true), (.film(start: 300_000), false, true), (.film(start: 300_000), true, false),
      (.film(start: 1000), nil, false), (.film(), nil, false), (.dash(start: 300_000), nil, false),
    ] as [(SkyOpenRequest, Bool?, Bool)] {
      let mpv = MpvRig()
      var request = request
      request.source.isLiveHint = hint
      mpv.load(request)
      mpv.port.takes()
      mpv.port.starts()
      mpv.port.opens(isSeekable: false)
      mpv.run(1)
      let failure = FailureMapper.wholeFileOnly.failure
      XCTAssertEqual(mpv.told, [isRefused ? "failed, \(failure.kind): \(failure.message)" : "loaded"])
      XCTAssertEqual(mpv.port.asked.contains("pause=yes"), isRefused, "nothing plays on behind it")
      XCTAssertEqual(mpv.reading?.snapshot.isSeekable, false)
      // By itself mpv tells it only some time after the film is open.
      let isAsked = try XCTUnwrap(mpv.port.asked.firstIndex(of: "seekable?"))
      XCTAssertLessThan(isAsked, try XCTUnwrap(mpv.port.asked.firstIndex(of: "track-list?")))
    }
  }

  func testWhatIsLoadedBeginsWithThePieceThatItPlaysIn() {
    let mpv = MpvRig()
    mpv.play(.dash(), at: 50)
    XCTAssertNil(mpv.backend.reading().snapshot.bufferedFromMs, "mpv says nothing of it")
    for (pieces, from) in [
      ([20...80.0], 20_000), ([300...330, 41.5...80], 41_500), ([50...80], 50_000), ([300...330], nil),
      ([-1...80], 0),
    ] as [([ClosedRange<Double>], Int64?)] {
      mpv.port.stands(at: 50, pieces: pieces)
      XCTAssertEqual(mpv.backend.reading().snapshot.bufferedFromMs, from)
    }
  }

  /// While the main thread is busy no picture comes out, and the sound goes on.
  func testAPlaceThatMpvSaidLongAgo() {
    let mpv = MpvRig()
    mpv.play(.dash(), at: 50)
    func place(_ age: Double) -> Int64 {
      mpv.port.age = age
      return mpv.backend.reading().snapshot.positionMs
    }
    XCTAssertEqual(place(0), 50_000)
    XCTAssertEqual(place(0.7), 50_700)
    XCTAssertEqual(place(60), 52_000, "then it stands")
    var settings = SkySettings()
    settings.rate = 2
    mpv.backend.apply(settings)
    XCTAssertEqual(place(0.7), 51_400)

    mpv.port.stands(at: 50, ahead: 0.5)
    XCTAssertEqual(place(0.7), 50_500, "there is no more to play")
    mpv.port.stands(at: 50)
    mpv.port.say(values: ["paused-for-cache": .flag(true)])
    XCTAssertEqual(place(0.7), 50_000, "it waits for data")
    mpv.port.say(values: ["paused-for-cache": .flag(false)])
    XCTAssertEqual(place(0.7), 51_400)
    mpv.seek(to: 300, keyframe: false, number: 1)
    mpv.port.seeksOff()
    XCTAssertEqual(place(0.7), 50_000, "it is on its way")
    mpv.port.shows(at: 300)
    XCTAssertEqual(place(0), 300_000)
    mpv.backend.pause()
    XCTAssertEqual(place(0.7), 300_000, "nobody lets it play")

    let last = MpvRig()
    last.play(.dash(), at: 599.8)
    last.port.age = 0.7
    XCTAssertEqual(last.backend.reading().snapshot.positionMs, 600_000, "a film has an end")
  }

  func testATimeThatIsNoNumberShowsAsZero() {
    let mpv = MpvRig()
    mpv.play(.dash(), at: 50)
    mpv.port.say(
      .seeks,
      values: [
        "time-pos": .number(.nan), "duration": .number(.infinity),
        "demuxer-cache-state": .map(["cache-end": .number(-.infinity)]),
      ])
    XCTAssertEqual(mpv.reading?.snapshot.positionMs, 0)
    XCTAssertEqual(mpv.reading?.snapshot.durationMs, 0)
    XCTAssertEqual(mpv.reading?.snapshot.bufferedMs, 0)
    XCTAssertEqual(Int64(milliseconds: -3), 0, "before the first picture of a film whose clock begins earlier")
    XCTAssertEqual(Int64(milliseconds: 12.0004), 12_000)
  }

  func testWhatMpvStillSaysOfTheFilmBeforeCountsForNothing() {
    let mpv = MpvRig()
    mpv.play(.dash(), at: 50)
    let told = mpv.told
    mpv.load(.dash())
    mpv.port.say(
      .shows, .line(prefix: "ffmpeg", level: "warn", text: "http: HTTP error 403 Forbidden", bufferEnd: 50),
      values: ["eof-reached": .flag(true)])
    XCTAssertEqual(mpv.reading?.phase, .loading)
    XCTAssertEqual(mpv.reading?.pictureIsUp, false)
    XCTAssertEqual(mpv.reading?.snapshot.durationMs, 0)
    mpv.port.say(.ended(1, error: -13))
    mpv.run(1)
    XCTAssertEqual(mpv.told, told)

    mpv.port.takes()
    mpv.port.starts()
    mpv.port.say(.ended(2, error: -13))
    mpv.run(1)
    XCTAssertEqual(mpv.told, told + ["failed, network: mpv -13"], "and no word of the 403")
  }

  /// Until the new film begins, a loss at its place is still one of the old film.
  func testWhatTheOldFilmLosesIsNotLostToTheNewOne() {
    let mpv = MpvRig()
    mpv.play(.dash(), at: 50)
    mpv.load(.dash(start: 50_000))
    func loses() {
      mpv.port.say(
        .line(
          prefix: "ffmpeg/demuxer", level: "warn", text: "dash: Failed to open fragment of playlist", bufferEnd: 50))
      mpv.look()
    }
    loses()
    XCTAssertEqual(mpv.told, ["loaded"])
    mpv.port.takes()
    loses()
    XCTAssertEqual(mpv.told, ["loaded"], "it has only taken the new one")
    mpv.port.starts()
    mpv.port.opens()
    mpv.port.shows(at: 50)
    mpv.run(1)
    XCTAssertEqual(mpv.told, ["loaded", "loaded"])
  }

  func testOfTwoLoadsInOneBreathOnlyTheLastCounts() {
    let mpv = MpvRig()
    mpv.load(.film("one.mpd", type: .dash))
    mpv.load(.film("two.mpd", type: .dash))
    mpv.port.takes()
    mpv.port.starts()
    mpv.port.say(.loaded, .shows, .ended(1, error: nil))
    XCTAssertEqual(mpv.told, [])
    XCTAssertEqual(mpv.backend.reading().phase, .loading)
    mpv.port.takes()
    mpv.port.starts()
    mpv.port.opens()
    XCTAssertEqual(mpv.told, ["loaded"])
  }

  func testAnOldFilmIsNotTakenForTheNewOneThatMpvHasOnlyTaken() {
    let mpv = MpvRig()
    mpv.play(.dash(), at: 50)
    mpv.load(.dash())
    mpv.port.takes()
    mpv.port.say(.shows, .loaded)
    XCTAssertEqual(mpv.reading?.phase, .loading)
    XCTAssertEqual(mpv.told, ["loaded"], "that was the first one")
  }

  func testALoadWaitsUntilTheSoundIsOurs() {
    let mpv = MpvRig()
    mpv.stage.isReadyAtOnce = false
    mpv.load(.film("one.mpd", type: .dash))
    mpv.load(.film("two.mpd", type: .dash))
    XCTAssertEqual(mpv.port.loads.count, 0)
    mpv.stage.isReady()
    XCTAssertEqual(mpv.port.loads.map { $0.command[1] }, ["https://films.example/two.mpd"])

    mpv.load(.film("three.mpd", type: .dash))
    mpv.backend.stop(forNext: false) {}
    mpv.stage.isReady()
    XCTAssertEqual(mpv.port.loads.count, 1)
  }

  func testALoadThatMpvRefusesHasFailed() {
    let mpv = MpvRig()
    mpv.load(.dash())
    mpv.port.answers("loadfile", error: -4)
    mpv.run(0.5)
    XCTAssertEqual(mpv.told, ["failed, unknown: mpv -4"])
  }

  /// mpv would go on with what stands in it, and that has none of our options: no headers, and no pause.
  func testAListOfFilmsIsStoppedBeforeMpvGoesOn() {
    let mpv = MpvRig()
    mpv.load(.dash())
    mpv.port.takes()
    mpv.port.starts()
    mpv.port.forget()
    mpv.port.say(.ended(1, error: -17), .waits)
    XCTAssertEqual(mpv.port.asked, ["stop", "go on"])

    mpv.load(.dash())
    mpv.port.takes()
    mpv.port.starts()
    mpv.stage.isReadyAtOnce = false
    mpv.load(.film("next.mpd", type: .dash))
    mpv.port.forget()
    mpv.port.say(.ended(2, error: -17), .waits)
    XCTAssertEqual(mpv.port.asked, ["stop", "go on"], "the next film still waits for the sound")
  }

  func testAFilmThatIsOnItsWayIsNotStoppedForTheListBefore() {
    for isTaken in [false, true] {
      let mpv = MpvRig()
      mpv.load(.dash())
      mpv.port.takes()
      mpv.port.starts()
      mpv.load(.film("next.mpd", type: .dash))
      if isTaken { mpv.port.takes() }
      mpv.port.forget()
      mpv.port.say(.ended(1, error: -17), .waits)
      XCTAssertEqual(mpv.port.asked, ["go on"], "it has taken the list's place")
    }
  }

  // MARK: the wish to play

  func testAWishThatComesBeforeTheFilmBeginsIsSaidAgain() {
    for isPaused in [true, false] {
      let mpv = MpvRig()
      mpv.load(.dash(autoPlay: isPaused))
      XCTAssertEqual(mpv.port.loads[0].options["pause"], isPaused ? "no" : "yes")
      isPaused ? mpv.backend.pause() : mpv.backend.play()
      mpv.port.takes()
      mpv.port.forget()
      mpv.port.starts()
      XCTAssertEqual(mpv.port.asked, [isPaused ? "pause=yes" : "pause=no"], "its own options come after that")
      mpv.port.opens()
      mpv.port.shows(at: 0, isPaused: isPaused)
      XCTAssertEqual(mpv.reading?.snapshot.paused, isPaused)
      XCTAssertEqual(mpv.reading?.phase, isPaused ? .paused : .playing)
    }
  }

  func testAFilmThatPlaysAsItWasLoadedIsToldNothing() {
    let mpv = MpvRig()
    mpv.load(.dash())
    mpv.backend.pause()
    mpv.backend.play()
    mpv.port.takes()
    mpv.port.forget()
    mpv.port.starts()
    XCTAssertEqual(mpv.port.asked, [])
  }

  /// Else the next load would begin paused, and nobody had asked for that.
  func testALateEchoIsNoWish() {
    let mpv = MpvRig()
    mpv.play(.dash())
    mpv.backend.pause()
    mpv.backend.play()
    mpv.port.say(values: ["pause": .flag(true), "core-idle": .flag(true)])
    XCTAssertEqual(mpv.reading?.snapshot.paused, false)
    XCTAssertEqual(mpv.reading?.phase, .paused, "that is what it does at this moment")
    mpv.port.say(values: ["pause": .flag(false), "core-idle": .flag(false)])
    XCTAssertEqual(mpv.reading?.phase, .playing)
  }

  func testPlayingOnNeverLooksLikeWaitingForData() {
    let mpv = MpvRig()
    mpv.play(.dash(autoPlay: false))
    XCTAssertEqual(mpv.reading?.phase, .paused)
    mpv.backend.play()
    XCTAssertEqual(mpv.backend.reading().phase, .paused, "mpv hasn't heard of it yet")
    XCTAssertEqual(mpv.backend.reading().snapshot.paused, false)
    XCTAssertEqual(mpv.port.asked.last, "pause=no")
    mpv.backend.pause()
    XCTAssertEqual(mpv.port.asked.last, "pause=yes")
  }

  func testAPauseHoldsForAnEngineThatHasFailed() {
    let mpv = MpvRig()
    mpv.play(.dash())
    mpv.port.say(.ended(1, error: -13))
    mpv.run(0.5)
    XCTAssertEqual(mpv.told, ["loaded", "failed, network: mpv -13"])
    mpv.port.forget()
    mpv.backend.pause()
    XCTAssertEqual(mpv.port.asked, ["pause=yes"])
    mpv.load(.dash())
    XCTAssertEqual(mpv.port.loads.last?.options["pause"], "no", "the next load goes by its request alone")
    XCTAssertEqual(mpv.backend.reading().snapshot.paused, false)
  }

  func testWaitingForDataShows() {
    let mpv = MpvRig()
    mpv.play(.dash())
    mpv.port.say(values: ["paused-for-cache": .flag(true), "core-idle": .flag(true)])
    XCTAssertEqual(mpv.reading?.phase, .rebuffering)
    XCTAssertEqual(mpv.told, ["loaded"])
  }

  // MARK: seeks

  func testASeekIsOverWithThePictureOfItsPlace() {
    let mpv = MpvRig()
    mpv.play(.dash())
    mpv.seek(to: 300, number: 7)
    mpv.seek(to: 12.3456, keyframe: true, number: 8)
    XCTAssertEqual(mpv.port.asked.suffix(2), ["seek 300.000 absolute+exact", "seek 12.346 absolute+keyframes"])
    XCTAssertEqual(mpv.told, ["loaded", "seek 7 is over"], "the newer one took its place")
    mpv.port.shows(at: 0)
    XCTAssertEqual(mpv.told.last, "seek 7 is over", "a picture from before")
    mpv.port.seeksOff()
    mpv.port.shows(at: 300)
    XCTAssertEqual(mpv.told.last, "seek 7 is over", "that was the first seek's picture")
    mpv.port.seeksOff()
    mpv.port.shows(at: 12)
    XCTAssertEqual(mpv.told.last, "seek 8 is over")
    XCTAssertEqual(mpv.reading?.snapshot.positionMs, 12_000)
  }

  /// mpv takes the second before it has gone for the first: it goes there only once.
  func testTwoSeeksThatMpvMakesOneOfAreOver() {
    let mpv = MpvRig()
    mpv.play(.dash())
    mpv.seek(to: 300, number: 1)
    mpv.seek(to: 200, number: 2)
    mpv.port.answers("seek")
    mpv.port.seeksOff()
    mpv.port.shows(at: 200)
    XCTAssertEqual(mpv.told, ["loaded", "seek 1 is over", "seek 2 is over"])
  }

  /// Near the end the reader is soon through, and asks for one fragment too many. mpv names the old buffer's end then,
  /// and still does a moment after the seek has landed.
  func testASeekRightBehindTheFirstPictureStaysWhereItWent() {
    for (seeks, hasLooked) in [([54.0], false), ([30, 0, 54], false), ([54], true)] {
      let mpv = MpvRig()
      mpv.play(.dash(), length: 60)
      if hasLooked { mpv.look() }
      for (number, place) in seeks.enumerated() { mpv.seek(to: place, number: number + 1) }
      for _ in seeks.dropLast() { mpv.port.answers("seek") }
      mpv.port.seeksOff()
      lose(mpv, said: 2)
      mpv.port.shows(at: 54, ahead: 2 - 54)
      mpv.port.forget()
      XCTAssertEqual(mpv.backend.reading().snapshot.positionMs, 54_000, "\(seeks)")
      mpv.run(0.25)
      mpv.port.stands(at: 55.25, ahead: 4.75)
      XCTAssertEqual(mpv.backend.reading().snapshot.positionMs, 55_250, "\(seeks)")
      mpv.run(1, every: 1)
      play(mpv, 55.5, 58)
      XCTAssertEqual(mpv.port.asked.filter { $0.hasPrefix("seek ") }, [], "\(seeks)")
      XCTAssertEqual(mpv.backend.reading().snapshot.positionMs, 58_000, "\(seeks)")
      XCTAssertEqual(mpv.told, ["loaded"] + seeks.indices.map { "seek \($0 + 1) is over" })
    }
  }

  /// On a slow line the picture stands for a moment where the seek went.
  func testBehindASeekNoOtherSeekFollows() {
    for hasLooked in [false, true] {
      let mpv = MpvRig()
      mpv.play(.dash(), length: 60)
      if hasLooked { mpv.look() }
      mpv.seek(to: 54, number: 1)
      mpv.port.seeksOff()
      lose(mpv, said: 2)
      mpv.port.shows(at: 54, ahead: 2 - 54)
      mpv.port.forget()
      mpv.port.stands(at: 54, ahead: 6)
      mpv.run(1)
      XCTAssertEqual(mpv.port.asked.filter { $0.hasPrefix("seek ") }, [], "\(hasLooked)")
    }
  }

  func testASeekThatMpvRefusesIsOverToo() {
    let mpv = MpvRig()
    mpv.play(.dash())
    mpv.seek(to: 300, number: 1)
    mpv.port.answers("seek", error: -12)
    XCTAssertEqual(mpv.told.last, "seek 1 is over")

    // Or it says yes, and nothing comes of it.
    mpv.seek(to: 300, number: 2)
    mpv.port.answers("seek")
    mpv.run(0.75)
    XCTAssertEqual(mpv.told.last, "seek 1 is over")
    mpv.run(0.75)
    XCTAssertEqual(mpv.told.last, "seek 2 is over")
  }

  func testASeekMayTakeAsLongAsItsServerDoes() {
    let mpv = MpvRig()
    mpv.play(.dash())
    mpv.seek(to: 300, number: 1)
    mpv.port.seeksOff()
    mpv.run(5)
    XCTAssertEqual(mpv.told, ["loaded"])
  }

  func testASeekBeforeTheFirstPictureLandsWithIt() {
    let mpv = MpvRig()
    mpv.load(.dash())
    mpv.port.takes()
    mpv.port.starts()
    mpv.port.opens()
    mpv.seek(to: 300, number: 1)
    mpv.port.seeksOff()
    mpv.port.shows(at: 300)
    XCTAssertEqual(mpv.told, ["loaded", "seek 1 is over"])
    XCTAssertEqual(mpv.reading?.pictureIsUp, true)
  }

  /// HLS never lands at its very end.
  func testNoSeekGoesToTheVeryEnd() {
    let mpv = MpvRig()
    mpv.play(.hls())
    mpv.seek(to: 600, number: 1)
    mpv.seek(to: 4000, number: 2)
    mpv.seek(to: -3, number: 3)
    XCTAssertEqual(
      mpv.port.asked.suffix(3),
      ["seek 599.900 absolute+exact", "seek 599.900 absolute+exact", "seek 0.000 absolute+exact"])
  }

  // MARK: ends

  func testAFilmThatHasPlayedToItsEndIsOverOnce() {
    let mpv = MpvRig()
    mpv.play(.dash(), at: 599)
    mpv.port.ends(at: 599.96)
    XCTAssertEqual(mpv.told, ["loaded"], "a line may still say that something was missing")
    mpv.run(0.25)
    XCTAssertEqual(mpv.told, ["loaded", "over at 599.96"])
    XCTAssertEqual(mpv.port.asked.last, "pause=yes", "nothing runs at the last picture")
    mpv.run(3)
    XCTAssertEqual(mpv.told.count, 2)
    XCTAssertEqual(mpv.backend.reading().snapshot.paused, false, "and nobody has paused it")
    XCTAssertEqual(mpv.backend.reading().snapshot.positionMs, 599_960)
  }

  func testAnEndBehindALossIsABreakAtThatPlace() {
    let mpv = MpvRig()
    mpv.play(.dash(), at: 100)
    mpv.look()
    mpv.port.say(
      .line(prefix: "ffmpeg/demuxer", level: "warn", text: "dash: Failed to open fragment of playlist", bufferEnd: 130))
    mpv.port.stands(at: 128.5, ahead: 1.5)
    mpv.run(0.25)
    XCTAssertEqual(mpv.told, ["loaded"], "what is loaded still plays")
    mpv.port.stands(at: 129.8, ahead: 0.2)
    mpv.look()
    XCTAssertEqual(mpv.told, ["loaded", "over at 129.8: The connection was lost"])
    mpv.port.ends(at: 600, loadedTo: 130)
    mpv.run(1)
    XCTAssertEqual(mpv.told.count, 2)
    XCTAssertEqual(mpv.backend.reading().snapshot.positionMs, 129_800, "mpv's own clock says the length")
  }

  /// `ended` would start the next episode. mpv shows a picture that it hasn't got, and its clock says the length.
  func testAFilmThatHasNothingWhereItBeginsIsOverThere() {
    let mpv = MpvRig()
    mpv.load(.dash(start: 300_000))
    mpv.port.takes()
    mpv.port.starts()
    mpv.port.opens()
    mpv.port.values["demuxer-cache-state"] = .map(["eof": .flag(true), "idle": .flag(true), "total-bytes": .number(0)])
    mpv.port.say(
      .shows,
      values: [
        "time-pos": .number(600), "seeking": .flag(false), "pause": .flag(false), "core-idle": .flag(true),
        "eof-reached": .flag(true),
      ])
    mpv.run(0.25)
    XCTAssertEqual(mpv.told, ["loaded", "over at 300.0"])
  }

  func testAnEndThatComesBeforeItsLinesIsNoEnd() {
    let mpv = MpvRig()
    mpv.play(.dash(), at: 129.8)
    mpv.port.stands(at: 129.8, ahead: 0.2)
    mpv.look()
    mpv.port.ends(at: 600, loadedTo: 130)
    mpv.look()
    XCTAssertEqual(mpv.backend.reading().snapshot.positionMs, 129_800, "no picture is where nothing was loaded")
    mpv.port.say(
      .line(prefix: "ffmpeg/demuxer", level: "warn", text: "dash: Failed to open fragment of playlist", bufferEnd: 130))
    mpv.run(0.25)
    XCTAssertEqual(mpv.told, ["loaded", "over at 129.8: The connection was lost"])
  }

  /// The line says no number, and mpv has none for its buffer yet.
  func testALossBeforeTheFirstPictureIsWhereTheLoadBegan() {
    let mpv = MpvRig()
    mpv.load(.dash(start: 50_000))
    mpv.port.takes()
    mpv.port.starts()
    mpv.port.opens()
    mpv.port.say(
      .line(prefix: "ffmpeg/demuxer", level: "warn", text: "dash: Failed to open fragment of playlist", bufferEnd: nil))
    mpv.port.shows(at: 50, ahead: 0)
    mpv.port.say(values: ["core-idle": .flag(true), "paused-for-cache": .flag(true)])
    mpv.run(1.5)
    XCTAssertEqual(mpv.told, ["loaded", "over at 50.0: The connection was lost"])
  }

  func testAFilmThatFailsSaysWhy() {
    let mpv = MpvRig()
    mpv.load(.dash())
    mpv.port.takes()
    mpv.port.starts()
    // Its events come before its lines.
    mpv.port.say(
      .ended(1, error: -17),
      .line(prefix: "ffmpeg", level: "warn", text: "http: HTTP error 403 Forbidden\n", bufferEnd: nil))
    XCTAssertEqual(mpv.told, [])
    mpv.run(0.25)
    XCTAssertEqual(mpv.told, ["failed, expired: HTTP 403"])
    XCTAssertEqual(mpv.port.asked.last, "stop", "an address may have been a list, and mpv would play what it names")
    mpv.run(3)
    XCTAssertEqual(mpv.told.count, 1)
  }

  func testAFilmThatFailsInTheMiddleKeepsItsPlaceAndItsLength() {
    let mpv = MpvRig()
    mpv.play(.dash(), at: 70)
    mpv.look()
    mpv.port.say(
      .ended(1, error: -13), .idle,
      values: ["time-pos": nil, "duration": nil, "seekable": nil, "demuxer-cache-state": nil, "core-idle": .flag(true)])
    XCTAssertEqual(mpv.backend.reading().phase, .rebuffering)
    XCTAssertEqual(mpv.backend.reading().snapshot.positionMs, 70_000)
    XCTAssertEqual(mpv.backend.reading().snapshot.durationMs, 600_000)
    XCTAssertEqual(mpv.backend.reading().snapshot.isSeekable, true)
  }

  /// The next episode doesn't wait for the player's next look, which can be a second away.
  func testTheEndIsToldRightAway() {
    let mpv = MpvRig()
    mpv.play(.dash(), at: 599)
    mpv.look()
    mpv.port.ends(at: 599.96)
    mpv.clock.run(0.3)
    XCTAssertEqual(mpv.told, ["loaded", "over at 599.96"])
    XCTAssertEqual(mpv.clock.alarms, 0)
  }

  func testALoadOfAFilmThatHasPlayedAsksAgainForItsAddress() {
    let mpv = MpvRig()
    for hasPlayed in [false, true] {
      let load = SkyLoad(request: .dash(), hasPlayed: hasPlayed)
      mpv.backend.load(load)
      let options = MpvOptions.asking(for: load.request.source, hasPlayed: hasPlayed)
      XCTAssertEqual(mpv.port.loads.last?.options["stream-lavf-o"], options["stream-lavf-o"])
      XCTAssertEqual(mpv.port.loads.last?.options["network-timeout"], options["network-timeout"])
    }
    XCTAssertNotEqual(mpv.port.loads[0].options["stream-lavf-o"], mpv.port.loads[1].options["stream-lavf-o"])
  }

  /// It takes a moment to make sure that this is the end. No spinner comes up for it.
  func testTheLastPictureStandsWithoutASpinner() {
    let mpv = MpvRig()
    mpv.play(.dash(), at: 599)
    mpv.port.ends(at: 599.96)
    mpv.look()
    XCTAssertEqual(mpv.reading?.phase, .playing)
  }

  /// mpv keeps the film at its end. So whoever goes back there needs no new load.
  func testWhoeverGoesBackAtTheEndSeesTheFilmGoOn() {
    let mpv = MpvRig()
    mpv.play(.dash(), at: 599)
    mpv.port.ends(at: 599.96)
    mpv.seek(to: 412, number: 1)
    mpv.run(0.25)
    XCTAssertEqual(mpv.told, ["loaded"], "mpv hasn't gone there yet")
    mpv.port.seeksOff()
    mpv.port.shows(at: 412)
    mpv.run(3)
    XCTAssertEqual(mpv.told, ["loaded", "seek 1 is over"])
    XCTAssertEqual(mpv.reading?.phase, .playing)
  }

  func testASeekToTheEndLandsAndEndsInOneBreath() {
    let mpv = MpvRig()
    mpv.play(.dash())
    mpv.seek(to: 599.9, number: 1)
    mpv.port.seeksOff()
    mpv.port.stands(at: 599.96, ahead: 0, isWhole: true)
    mpv.port.say(
      .shows, values: ["seeking": .flag(false), "eof-reached": .flag(true), "core-idle": .flag(true)])
    mpv.run(0.5)
    XCTAssertEqual(mpv.told, ["loaded", "seek 1 is over", "over at 599.96"])
  }

  func testAnEndIsNotLostToASeekThatMpvRefuses() {
    let mpv = MpvRig()
    mpv.play(.dash(), at: 599)
    mpv.port.ends(at: 599.96)
    mpv.seek(to: 20, number: 1)
    mpv.port.answers("seek", error: -12)
    mpv.run(0.5)
    XCTAssertEqual(mpv.told, ["loaded", "seek 1 is over", "over at 599.96"])
  }

  /// One fragment was missing, and mpv would stand before the hole for as long as that is.
  /// The two lines may come in two breaths, and in between mpv says how far its buffer goes now.
  func testACutThatIsPickedUpInTheNextBreathIsNoLoss() {
    for isBehindAHole in [false, true] {
      let mpv = MpvRig()
      mpv.play(.dash(), at: 10)
      mpv.look()
      mpv.port.stands(at: 10.25, ahead: 7.75)
      mpv.run(0.25)
      if isBehindAHole { lose(mpv, said: 18) }
      mpv.port.stands(at: 10.3, ahead: 10.2)
      mpv.port.say(
        .line(
          prefix: "ffmpeg", level: "error", text: "http: Stream ends prematurely at 507904, should be 3143905",
          bufferEnd: 18))
      mpv.port.say(
        .line(
          prefix: "ffmpeg", level: "warn",
          text: "http: Will reconnect at 507904 in 1 second(s), error=Input/output error.", bufferEnd: 20.5))
      play(mpv, 10.5, 40)
      XCTAssertEqual(mpv.told, ["loaded"], "\(isBehindAHole)")
    }
  }

  /// The server says no to all the rest, and mpv's clock leaps to the length with the last picture.
  func testARefusedRestEndsWhereItWasLoaded() {
    let mpv = MpvRig()
    mpv.play(.dash(), at: 550, length: 600)
    for place in stride(from: 550.0, through: 589, by: 1) {
      mpv.port.stands(at: place, ahead: 590 - place, bytes: place * 1000)
      mpv.run(1, every: 1)
    }
    lose(mpv, said: 590)
    lose(mpv, said: 590)
    mpv.port.ends(at: 600, loadedTo: 592)
    XCTAssertEqual(mpv.backend.reading().snapshot.positionMs, 590_000)
    mpv.run(1)
    XCTAssertEqual(mpv.told.last, "over at 590.0: HTTP 404")
  }

  /// It was asked for a place that its clock doesn't have.
  func testAChannelWhoseClockBeganAnewIsLostWhereItStands() {
    let mpv = MpvRig()
    var request = SkyOpenRequest.dash(start: 3_600_000)
    request.source.isLiveHint = true
    mpv.load(request)
    mpv.port.takes()
    mpv.port.starts()
    mpv.port.say(
      .line(
        prefix: "ffmpeg", level: "error", text: "tcp: Connection to tcp://127.0.0.1:52096 failed: Connection refused",
        bufferEnd: 14),
      .line(prefix: "ffmpeg/demuxer", level: "warn", text: "dash: Failed to open fragment of playlist", bufferEnd: 14))
    mpv.port.opens(length: nil)
    mpv.port.shows(at: 10, ahead: 4)
    for tick in 0...40 {
      let place = min(10 + Double(tick) / 4, 14)
      mpv.port.stands(at: place, ahead: 14 - place)
      mpv.run(0.25)
    }
    XCTAssertEqual(mpv.told.last, "over at 13.0: The connection was lost")
  }

  func testAHoleIsJumpedOver() {
    let mpv = MpvRig()
    mpv.play(.dash(), at: 98)
    mpv.look()
    mpv.port.say(
      .line(prefix: "ffmpeg", level: "warn", text: "http: HTTP error 404 Not Found", bufferEnd: 100),
      .line(prefix: "ffmpeg/demuxer", level: "warn", text: "dash: Failed to open fragment of playlist", bufferEnd: 100))
    mpv.port.stands(at: 100, ahead: 30)
    mpv.run(1.5)
    XCTAssertEqual(mpv.port.asked.last, "seek 100.500 absolute+exact")
    mpv.port.seeksOff()
    mpv.port.shows(at: 104)
    mpv.run(1)
    XCTAssertEqual(mpv.told, ["loaded"], "the player has asked for no seek, and hears of none")
  }

  /// mpv says nothing at all there, so its last word gets older with every look, and the reckoned place with it.
  func testAHoleIsJumpedOverWhileMpvIsSilent() {
    for (period, rate) in [(0.25, 1.0), (1, 1), (0.25, 2), (1, 2), (0.25, 0.5)] {
      let mpv = MpvRig()
      var settings = SkySettings()
      settings.rate = rate
      mpv.backend.apply(settings)
      mpv.play(.dash(), at: 98)
      mpv.look()
      mpv.port.say(
        .line(prefix: "ffmpeg", level: "warn", text: "http: HTTP error 404 Not Found", bufferEnd: 100),
        .line(
          prefix: "ffmpeg/demuxer", level: "warn", text: "dash: Failed to open fragment of playlist", bufferEnd: 100))
      mpv.port.stands(at: 99.96, ahead: 30)
      mpv.port.forget()
      for look in 1...Int(3 / period) {
        mpv.port.age = Double(look) * period
        mpv.clock.run(period)
        mpv.look()
      }
      XCTAssertEqual(
        mpv.port.asked.filter { $0.hasPrefix("seek") }, ["seek 100.500 absolute+exact"],
        "a look each \(period) s, at \(rate)")
    }
  }

  /// A server on the same network says no before mpv has said how far its buffer goes.
  func testAHoleIsJumpedOverWhoseLineCameTooSoon() {
    for place in [100.0, 103.9] {
      let mpv = MpvRig()
      mpv.play(.dash(), at: 98)
      mpv.port.say(
        .line(prefix: "ffmpeg", level: "warn", text: "http: HTTP error 404 Not Found", bufferEnd: nil),
        .line(
          prefix: "ffmpeg/demuxer", level: "warn", text: "dash: Failed to open fragment of playlist", bufferEnd: nil))
      mpv.port.stands(at: 98.5, ahead: 30)
      mpv.run(0.25)
      mpv.port.stands(at: 99, ahead: 30)
      mpv.port.say(values: ["paused-for-cache": .flag(true)])
      mpv.run(2)
      XCTAssertFalse(mpv.port.asked.contains { $0.hasPrefix("seek ") }, "it waits for data, and stands before no hole")
      mpv.port.say(values: ["paused-for-cache": .flag(false)])
      mpv.port.stands(at: place, ahead: 30)
      mpv.run(3)
      let seek = String(format: "seek %.3f absolute+exact", place + 0.5)
      XCTAssertEqual(mpv.port.asked.filter { $0.hasPrefix("seek ") }, [seek])
    }
  }

  /// A fragment is missing. `said`: how far the buffer went by mpv's last word, which may be some fragments old.
  private func lose(_ mpv: MpvRig, said: Double?) {
    mpv.port.say(
      .line(prefix: "ffmpeg", level: "warn", text: "http: HTTP error 404 Not Found", bufferEnd: said),
      .line(prefix: "ffmpeg/demuxer", level: "warn", text: "dash: Failed to open fragment of playlist", bufferEnd: said)
    )
  }

  private func play(_ mpv: MpvRig, _ from: Double, _ to: Double) {
    for place in stride(from: from, through: to, by: 0.25) {
      mpv.port.stands(at: place, ahead: 30)
      mpv.run(0.25)
    }
  }

  private func land(_ mpv: MpvRig, at place: Double) {
    mpv.port.answers("seek")
    mpv.port.shows(at: place)
    mpv.look()
  }

  private func seeks(_ mpv: MpvRig) -> [String] { mpv.port.asked.filter { $0.hasPrefix("seek ") } }

  func testAHoleIsJumpedOverWhoseLineSaysAnEarlierPlace() {
    let mpv = MpvRig()
    mpv.play(.dash(), at: 0)
    mpv.look()
    lose(mpv, said: 6)
    play(mpv, 0, 18)
    mpv.run(3)
    XCTAssertEqual(seeks(mpv), ["seek 18.500 absolute+exact"])
  }

  func testTwoHolesAreJumpedOverThatCameBeforeThePicture() {
    let mpv = MpvRig()
    mpv.play(.dash(), at: 11)
    lose(mpv, said: nil)
    lose(mpv, said: nil)
    play(mpv, 11, 18)
    mpv.run(3)
    land(mpv, at: 24)
    play(mpv, 24, 36)
    mpv.run(3)
    XCTAssertEqual(seeks(mpv), ["seek 18.500 absolute+exact", "seek 36.500 absolute+exact"])
  }

  /// mpv still has the film in hand, and says nothing of it any more.
  func testAHoleIsJumpedOverAgainWhenTheViewerGoesBack() {
    let mpv = MpvRig()
    mpv.play(.dash(), at: 11)
    mpv.look()
    lose(mpv, said: 18)
    play(mpv, 11, 18)
    mpv.run(3)
    land(mpv, at: 24)
    play(mpv, 24, 27)
    play(mpv, 15, 17)
    mpv.port.stands(at: 18, ahead: 30)
    mpv.port.say(values: ["paused-for-cache": .flag(true)])
    mpv.run(3)
    XCTAssertEqual(seeks(mpv).count, 1, "it waits for data")
    mpv.port.say(values: ["paused-for-cache": .flag(false)])
    mpv.run(3)
    XCTAssertEqual(seeks(mpv), ["seek 18.500 absolute+exact", "seek 18.500 absolute+exact"])
  }

  /// On AirPlay it can be two seconds.
  func testAPictureThatWaitsForItsSoundStandsBeforeNoHole() {
    let mpv = MpvRig()
    mpv.play(.dash(), at: 11)
    lose(mpv, said: nil)
    mpv.port.stands(at: 11, ahead: 30)
    mpv.run(2)
    XCTAssertEqual(seeks(mpv), [])
    play(mpv, 11.25, 18)
    mpv.run(3)
    XCTAssertEqual(seeks(mpv), ["seek 18.500 absolute+exact"])
  }

  /// The player looks once a second while a film plays, and four times while it waits.
  func testOneJumpIsEnoughWhereTheSoundComesLateBehindIt() {
    for period in [0.25, 1] {
      for (parts, late) in [(1, 2.0), (3, 1), (3, 2), (1, 4), (3, 4)] {
        for said in [18.0, nil] {
          let mpv = MpvRig()
          mpv.play(.dash(), at: 11)
          mpv.look()
          for _ in 0..<parts { lose(mpv, said: said) }
          play(mpv, 11, 18)
          mpv.run(3)
          mpv.port.answers("seek")
          for place in [18.5, 18 + Double(parts) * 6] {
            mpv.port.shows(at: place)
            mpv.run(period, every: period)
          }
          mpv.run(late, every: period)
          XCTAssertEqual(
            seeks(mpv), ["seek 18.500 absolute+exact"], "\(parts) parts, \(late) s, a look each \(period) s")
        }
      }
    }
  }

  /// Two seconds of film lie between them.
  func testTheNextHoleIsJumpedOverRightBehindTheFirst() {
    for said in [(18.0, 22.0), nil] {
      let mpv = MpvRig()
      mpv.play(.dash(), at: 11)
      mpv.look()
      lose(mpv, said: said?.0)
      lose(mpv, said: said?.1)
      play(mpv, 11, 18)
      mpv.run(3)
      land(mpv, at: 20)
      play(mpv, 20, 22)
      mpv.run(3)
      XCTAssertEqual(seeks(mpv), ["seek 18.500 absolute+exact", "seek 22.500 absolute+exact"])
    }
  }

  /// Short parts, or a look that comes late: only a moment of film lies between the landing and the next hole. The picture
  /// has run by then, so it doesn't wait for its sound any more.
  func testTheNextHoleIsJumpedOverAtOnceHoweverCloseItIs() {
    for (apart, late) in [(0.4, 0.0), (0.8, 0), (1.6, 0), (0.8, 2), (1.6, 2)] {
      for (period, hasWord) in [(0.25, true), (0.25, false), (1, true), (1, false)] {
        let mpv = MpvRig()
        mpv.play(.dash(), at: 11)
        mpv.look()
        lose(mpv, said: hasWord ? 18 : nil)
        lose(mpv, said: hasWord ? 20 + apart : nil)
        play(mpv, 11, 18)
        mpv.run(3)
        land(mpv, at: 20)
        mpv.run(late, every: period)
        let row = "\(apart) s behind it, sound \(late) s late, a look each \(period) s, with a word: \(hasWord)"
        XCTAssertEqual(seeks(mpv).count, 1, row)
        for tick in 1..<Int(apart / 0.2) {
          mpv.port.stands(at: 20 + Double(tick) * 0.2, ahead: 30)
          if period < 1 { mpv.run(0.2, every: 0.2) } else { mpv.clock.run(0.2) }
        }
        mpv.port.stands(at: 20 + apart, ahead: 30)
        var stood = 0.0
        while seeks(mpv).count < 2, stood < 8 {
          mpv.run(period, every: period)
          stood += period
        }
        XCTAssertEqual(seeks(mpv).last, String(format: "seek %.3f absolute+exact", 20.5 + apart), row)
        // Ten pictures are few, and without a word it could as well be a film that stutters.
        XCTAssertLessThanOrEqual(stood, hasWord || apart > 0.5 ? 2 * max(period, 0.5) : 4, row)
      }
    }
  }

  /// The first look behind the jump sees the picture less than a second before the next hole.
  func testTheNextHoleIsJumpedOverAlsoWhereALookComesLate() {
    let mpv = MpvRig()
    mpv.play(.dash(), at: 11)
    mpv.look()
    lose(mpv, said: 18)
    for _ in 0..<3 { lose(mpv, said: 22) }
    play(mpv, 11, 18)
    mpv.run(3)
    mpv.port.answers("seek")
    mpv.port.shows(at: 21.2)
    mpv.run(1, every: 1)
    mpv.port.stands(at: 22, ahead: 30)
    mpv.run(2, every: 1)
    XCTAssertEqual(seeks(mpv), ["seek 18.500 absolute+exact", "seek 22.500 absolute+exact"])
  }

  /// It plays at 64 with a buffer up to 114, and the viewer jumps back to 20. mpv tells of what is missing there within
  /// milliseconds, and only a moment later where its buffer ends now. `isHeld`: it still has that place.
  private func jumpBack(isHeld: Bool = false, end: Double = 114, _ lines: (MpvRig) -> Void) -> MpvRig {
    let mpv = MpvRig()
    mpv.play(.dash(), at: 60)
    mpv.port.stands(at: 64, ahead: end - 64, seeks: 1)
    mpv.look()
    mpv.seek(to: 20, number: 1)
    // mpv hasn't taken it yet, and still says 64.
    mpv.look()
    mpv.port.seeksOff()
    lines(mpv)
    mpv.look()
    mpv.port.stands(at: 20, ahead: isHeld ? 94 : 5, seeks: isHeld ? 1 : 2)
    mpv.port.shows(at: 20, ahead: isHeld ? 94 : 5)
    mpv.look()
    return mpv
  }

  private func loseTheConnection(_ mpv: MpvRig, said: Double? = 114) {
    for text in [
      "tcp: Connection to tcp://127.0.0.1:1 failed: Connection refused", "dash: Failed to open fragment of playlist",
    ] {
      let prefix = text.hasPrefix("tcp") ? "ffmpeg" : "ffmpeg/demuxer"
      mpv.port.logs(.line(prefix: prefix, level: "warn", text: text, bufferEnd: said))
    }
  }

  func testAHoleRightBehindAJumpBackIsJumpedOver() {
    // The player hears of the end in whole milliseconds, and the line says it as it is.
    for said in [114.0, 113.9996, nil, 22] {
      let mpv = jumpBack(end: said == 113.9996 ? 113.9996 : 114) { lose($0, said: said) }
      play(mpv, 20, 22)
      mpv.run(1)
      XCTAssertEqual(seeks(mpv), ["seek 20.000 absolute+exact", "seek 22.500 absolute+exact"], "\(said ?? -1)")
    }
  }

  /// mpv says its new end between the server's answer and what came of it.
  func testARefusalRightBehindAJumpBackStaysOne() {
    let mpv = jumpBack { mpv in
      mpv.port.say(
        .line(prefix: "ffmpeg", level: "warn", text: "http: HTTP error 404 Not Found", bufferEnd: 114),
        .line(prefix: "ffmpeg/demuxer", level: "warn", text: "dash: Failed to open fragment of playlist", bufferEnd: 21)
      )
    }
    play(mpv, 20, 22)
    mpv.run(1)
    XCTAssertFalse(mpv.told.contains { $0.hasPrefix("over") }, "\(mpv.told)")
    XCTAssertEqual(seeks(mpv), ["seek 20.000 absolute+exact", "seek 22.500 absolute+exact"])
  }

  func testAConnectionLostRightBehindAJumpBackBreaksItOffThere() {
    for said in [114.0, nil] {
      let mpv = jumpBack { loseTheConnection($0, said: said) }
      mpv.run(1)
      XCTAssertEqual(mpv.told.filter { $0.hasPrefix("over at 20") }.count, 1, "\(said ?? -1): \(mpv.told)")
    }
  }

  /// Its reader is still at the end of the buffer, and that is where the connection was lost.
  func testAJumpBackWithinTheBufferLeavesABreakWhereItIs() {
    let mpv = jumpBack(isHeld: true) { loseTheConnection($0) }
    for place in stride(from: 20.0, through: 112, by: 1) {
      mpv.port.stands(at: place, ahead: 114 - place)
      mpv.run(1, every: 1)
    }
    XCTAssertFalse(mpv.told.contains { $0.hasPrefix("over") }, "\(mpv.told)")
    mpv.port.stands(at: 114, ahead: 0)
    mpv.run(2)
    XCTAssertTrue(mpv.told.contains { $0.hasPrefix("over at 114") }, "\(mpv.told)")
  }

  /// What was lost at the end of the old buffer is read once more on the way there.
  func testAJumpBackPastTheBufferForgetsWhatWasLostBefore() {
    // The last of it may be heard no sooner than with the jump.
    for isHeard in [true, false] {
      let mpv = MpvRig()
      mpv.play(.dash(), at: 60)
      mpv.port.stands(at: 64, ahead: 50, seeks: 1)
      mpv.look()
      loseTheConnection(mpv)
      if isHeard { mpv.look() }
      mpv.seek(to: 20, number: 1)
      mpv.port.seeksOff()
      mpv.port.stands(at: 20, ahead: 5, seeks: 2)
      mpv.port.shows(at: 20)
      mpv.look()
      for place in stride(from: 20.0, through: 118, by: 1) {
        mpv.port.stands(at: place, ahead: 30)
        mpv.run(1, every: 1)
      }
      XCTAssertFalse(mpv.told.contains { $0.hasPrefix("over") }, "\(isHeard): \(mpv.told)")
    }
  }

  /// Back too far, and a little forward again, before mpv has said where its buffer ends now.
  func testTwoQuickJumpsLeaveNothingAtTheOldEnd() {
    let mpv = MpvRig()
    mpv.play(.dash(), at: 60)
    mpv.port.stands(at: 64, ahead: 50, seeks: 1)
    mpv.look()
    mpv.seek(to: 20, number: 1)
    mpv.port.seeksOff()
    loseTheConnection(mpv)
    mpv.look()
    mpv.seek(to: 30, number: 2)
    mpv.port.stands(at: 30, ahead: 5, seeks: 3)
    mpv.port.shows(at: 30)
    mpv.look()
    for place in stride(from: 30.0, through: 118, by: 1) {
      mpv.port.stands(at: place, ahead: 30)
      mpv.run(1, every: 1)
    }
    XCTAssertFalse(mpv.told.contains { $0.hasPrefix("over") }, "\(mpv.told)")
  }

  func testASeekWhoseSoundComesLateStandsBeforeNoHole() {
    let mpv = MpvRig()
    mpv.play(.dash(), at: 11)
    mpv.look()
    lose(mpv, said: 18)
    play(mpv, 11, 14)
    mpv.seek(to: 60, number: 1)
    mpv.run(1, every: 1)
    mpv.port.answers("seek")
    mpv.port.shows(at: 60)
    mpv.port.stands(at: 60, ahead: 30)
    mpv.run(2, every: 1)
    XCTAssertEqual(seeks(mpv), ["seek 60.000 absolute+exact"])
  }

  func testAFilmOfAFewPicturesIsMovedOnOnceAtMost() {
    let mpv = MpvRig()
    mpv.play(.dash(), at: 0)
    lose(mpv, said: nil)
    for picture in 0..<12 {
      mpv.port.stands(at: Double(picture) * 3, ahead: 30)
      mpv.run(3)
    }
    XCTAssertLessThan(seeks(mpv).count, 2)
  }

  func testAWrongKeyIsFoundOut() {
    let mpv = MpvRig()
    mpv.play(.dash())
    for _ in 0..<60 {
      mpv.port.say(.line(prefix: "vd", level: "warn", text: "Error while decoding frame!\n", bufferEnd: 30))
    }
    mpv.look()
    XCTAssertEqual(mpv.told, ["loaded", "failed, drm: A key is missing or doesn't fit"])
  }

  // MARK: stops

  func testAStopIsDoneWhenMpvHasLetGo() {
    let mpv = MpvRig()
    mpv.play(.dash())
    var done = 0
    mpv.backend.stop(forNext: true) { done += 1 }
    XCTAssertEqual(mpv.stage.asked.last, "hide", "no layer is taken down while it shows")
    XCTAssertEqual(mpv.port.asked.first { $0 == "stop" }, "stop")
    XCTAssertEqual(mpv.backend.reading().phase, .idle)
    mpv.port.answerAll()
    XCTAssertEqual(done, 0, "a film was loaded, so it isn't idle yet")
    mpv.port.say(.ended(1, error: nil), .idle, values: ["idle-active": .flag(true)])
    XCTAssertEqual(done, 1)
    XCTAssertEqual(mpv.stage.asked.last, "leave for the next")
    mpv.clock.run(3)
    XCTAssertEqual(done, 1)
    XCTAssertEqual(mpv.told, ["loaded"])
  }

  func testAStopIsDoneAfterASecondAtTheLatest() {
    let mpv = MpvRig()
    mpv.play(.dash())
    var done = 0
    mpv.backend.stop(forNext: false) { done += 1 }
    mpv.clock.run(0.9)
    XCTAssertEqual(done, 0)
    mpv.clock.run(0.2)
    XCTAssertEqual(done, 1)
    mpv.port.say(.idle)
    XCTAssertEqual(done, 1)
  }

  func testAStopWithNothingLoadedIsDoneAtOnce() {
    let mpv = MpvRig()
    var done = 0
    mpv.backend.stop(forNext: false) { done += 1 }
    XCTAssertEqual(done, 1)
    // It has failed, and mpv has let go long ago.
    mpv.play(.dash())
    mpv.port.say(.ended(1, error: -13), .idle)
    mpv.backend.stop(forNext: true) { done += 1 }
    XCTAssertEqual(done, 2)
  }

  /// mpv takes both in one go then. It never begins the film, and has no reason to say that it is idle.
  func testAStopRightBehindALoadIsDoneWhenMpvSaysThatItIsIdle() {
    let mpv = MpvRig()
    mpv.load(.dash())
    var done = 0
    mpv.backend.stop(forNext: true) { done += 1 }
    mpv.port.takes()
    XCTAssertEqual(done, 0)
    mpv.port.answerAll()
    XCTAssertEqual(done, 1)
    XCTAssertEqual(mpv.told, [])
  }

  /// The film would play on, and nobody would listen to it.
  func testAStopIsSaidAlsoWhereMpvWasIdleBeforeItsFilm() {
    let mpv = MpvRig()
    mpv.play(.dash())
    mpv.backend.stop(forNext: true) {}
    mpv.load(.dash())
    mpv.port.say(.ended(1, error: nil), .idle, values: ["idle-active": .flag(true)])
    mpv.port.forget()
    var done = 0
    mpv.backend.stop(forNext: false) { done += 1 }
    XCTAssertEqual(mpv.port.asked.first, "stop")
    XCTAssertEqual(done, 0)
    mpv.port.takes()
    mpv.port.starts()
    mpv.port.say(.ended(2, error: nil), .idle, values: ["idle-active": .flag(true)])
    XCTAssertEqual(done, 1)
  }

  func testAStopIsNotDoneByTheEndOfTheFilmBefore() {
    let mpv = MpvRig()
    mpv.play(.dash())
    mpv.backend.stop(forNext: true) {}
    mpv.load(.dash())
    var done = 0
    mpv.backend.stop(forNext: false) { done += 1 }
    mpv.port.say(.ended(1, error: nil), .idle)
    XCTAssertEqual(done, 0, "the second film is still on its way")
    mpv.port.takes()
    mpv.port.starts()
    mpv.port.say(.ended(2, error: nil), .idle)
    XCTAssertEqual(done, 1)
  }

  func testALoadTakesAStopBack() {
    let mpv = MpvRig()
    mpv.play(.dash())
    mpv.stage.forget()
    var done = 0
    mpv.backend.stop(forNext: false) { done += 1 }
    mpv.load(.dash())
    XCTAssertEqual(done, 1, "nobody waits for it any more")
    mpv.port.answerAll()
    mpv.port.say(.ended(1, error: nil), .idle)
    XCTAssertFalse(mpv.stage.asked.contains("leave"), "the sound session stays ours")
    mpv.port.takes()
    mpv.port.starts()
    mpv.port.opens()
    XCTAssertEqual(mpv.told, ["loaded", "loaded"])
    XCTAssertFalse(mpv.stage.asked.contains("show"), "the old picture isn't of this film")
    mpv.port.shows(at: 0)
    XCTAssertEqual(mpv.stage.asked.last, "show")
  }

  func testTheDoneOfAStopWaitsForTheSoundSession() {
    let mpv = MpvRig()
    mpv.stage.leavesAtOnce = false
    mpv.play(.dash())
    var done = 0
    mpv.backend.stop(forNext: false) { done += 1 }
    mpv.port.say(.ended(1, error: nil), .idle)
    XCTAssertEqual(mpv.stage.asked.last, "leave")
    XCTAssertEqual(done, 0)
    mpv.stage.hasLeft()
    XCTAssertEqual(done, 1)
  }

  // MARK: live

  func testALiveStreamShowsByWhatIsLoadedOfIt() {
    let mpv = MpvRig()
    mpv.load(.dash())
    mpv.port.takes()
    mpv.port.starts()
    mpv.port.opens(length: 24)
    mpv.port.shows(at: 0, ahead: 24)
    mpv.port.answerAll()
    XCTAssertEqual(mpv.reading?.snapshot.isLive, false, "a film whose last piece is on its way looks like this too")
    mpv.port.values["duration"] = .number(28)
    mpv.port.stands(at: 0.3, ahead: 27.7)
    mpv.clock.run(0.35)
    mpv.port.forget()
    mpv.port.answerAll()
    let reading = mpv.backend.reading()
    XCTAssertEqual(reading.snapshot.isLive, true)
    XCTAssertEqual(reading.snapshot.durationMs, 0)
    XCTAssertEqual(reading.snapshot.isSeekable, false)
    XCTAssertEqual(reading.snapshot.positionMs, 300)
    let plan = MpvBufferPlan(SkyOpenRequest.dash().budget, isDash: true, isLive: true)
    XCTAssertEqual(
      Set(mpv.port.asked), Set(plan.options.map { "\($0.key)=\($0.value)" }), "it would run past the edge")
  }

  /// Of a stream without a length mpv says how far it has read.
  func testHowFarItHasReadIsNoLength() {
    let mpv = MpvRig()
    mpv.load(.film("a.ts"))
    mpv.port.takes()
    mpv.port.starts()
    mpv.port.opens(length: 2)
    mpv.port.shows(at: 0, ahead: 2)
    XCTAssertEqual(mpv.backend.reading().snapshot.durationMs, 0)
    mpv.port.answerAll()
    mpv.port.stands(at: 0.3, ahead: 1.7, isWhole: true)
    XCTAssertEqual(mpv.backend.reading().snapshot.durationMs, 2000, "nothing more comes")
    mpv.port.stands(at: 0.3, ahead: 1.7)
    mpv.port.values["duration"] = .number(600)
    XCTAssertEqual(mpv.backend.reading().snapshot.durationMs, 600_000)
    mpv.port.answerAll()
    mpv.clock.run(0.35)
    mpv.port.answerAll()
    mpv.port.stands(at: 598, ahead: 2)
    XCTAssertEqual(mpv.backend.reading().snapshot.durationMs, 600_000, "the last piece is on its way")
  }

  /// A film that was never finished: a channel would be opened anew at its end.
  func testAFilmsContainerIsAFilmsAlsoWithoutALength() {
    for (format, isLive) in [("mkv", false), ("mov,mp4,m4a,3gp,3g2,mj2", false), ("avi", false), ("mpegts", true)] {
      let mpv = MpvRig()
      mpv.load(.film("a"))
      mpv.port.takes()
      mpv.port.starts()
      mpv.port.opens(length: 2)
      mpv.port.values["file-format"] = .text(format)
      mpv.port.shows(at: 0, ahead: 2)
      mpv.port.answerAll()
      mpv.port.values["duration"] = .number(5)
      mpv.port.stands(at: 0.3, ahead: 4.7)
      mpv.clock.run(0.35)
      mpv.port.answerAll()
      let snapshot = mpv.backend.reading().snapshot
      XCTAssertEqual(snapshot.isLive, isLive, format)
      XCTAssertEqual(snapshot.durationMs, 0, format)
      if isLive { continue }
      // All of it is there.
      mpv.port.values["duration"] = .number(60)
      mpv.port.stands(at: 40, ahead: 20, isWhole: true)
      XCTAssertEqual(mpv.backend.reading().snapshot.durationMs, 60_000, format)
    }
  }

  /// Of a stream without an end there is as much to go back and forward in as it holds.
  func testWhatItHoldsOfAStreamWithoutALength() {
    for (name, type, format, held) in [
      ("a.ts", SkySource.MediaType.progressive, "mpegts", 100.0...137), ("a.mkv", .progressive, "mkv", 100...137),
      ("a.m3u8", .hls, "hls", 100...137), ("a.mpd", .dash, "dash", nil),
    ] as [(String, SkySource.MediaType, String, ClosedRange<Double>?)] {
      for hint in [nil, false] {
        let mpv = MpvRig()
        var request = SkyOpenRequest.film(name, type: type)
        request.source.isLiveHint = hint
        mpv.load(request)
        mpv.port.takes()
        mpv.port.starts()
        mpv.port.opens(length: 140)
        mpv.port.values["file-format"] = .text(format)
        mpv.port.shows(at: 110, ahead: 30)
        mpv.port.answerAll()
        mpv.clock.run(0.35)
        mpv.port.answerAll()
        mpv.port.stands(at: 110, ahead: 30, pieces: [0...50, 100...140])
        XCTAssertEqual(mpv.backend.reading().held, hint == nil ? held : nil, name)
        mpv.port.stands(at: 110, ahead: 2, pieces: [109.5...112])
        XCTAssertNil(mpv.backend.reading().held, "\(name): nothing would be left to play")
      }
    }
  }

  /// Of a file without a size it knows no more than how far it has read.
  func testOnlyOfDashItsWordCounts() {
    for (name, type, isKnown) in [
      ("a.mpd", SkySource.MediaType.dash, true), ("a.m3u8", .hls, false), ("a.ts", .progressive, false),
    ] {
      let mpv = MpvRig()
      mpv.load(.film(name, type: type))
      mpv.port.takes()
      mpv.port.starts()
      mpv.port.opens(length: 24)
      mpv.port.shows(at: 0, ahead: 24)
      mpv.port.answerAll()
      mpv.clock.run(0.35)
      mpv.port.answerAll()
      XCTAssertEqual(mpv.backend.reading().snapshot.isLive, true, name)
      let isListed = type == .hls
      XCTAssertEqual(
        mpv.backend.reading().doubt, isKnown ? nil : LiveProof.Doubt(end: 24, isListed: isListed), name)
      mpv.port.stands(at: 0, ahead: 24, isWhole: true)
      XCTAssertEqual(
        mpv.backend.reading().doubt, isKnown ? nil : LiveProof.Doubt(end: nil, isListed: isListed),
        "\(name): it reads no more")
    }
  }

  func testAFilmIsNotLiveOnlyBecauseAllOfItIsLoaded() {
    for (ahead, isWhole) in [(600.0, true), (30.0, false)] {
      let mpv = MpvRig()
      mpv.load(.dash())
      mpv.port.takes()
      mpv.port.starts()
      mpv.port.opens()
      mpv.port.shows(at: 0, ahead: ahead)
      mpv.port.stands(at: 0.3, ahead: ahead - 0.3, isWhole: isWhole)
      mpv.port.answerAll()
      mpv.clock.run(1)
      mpv.port.answerAll()
      XCTAssertEqual(mpv.backend.reading().snapshot.isLive, false)
    }
  }

  func testWhereTheAppKnowsBetterNobodyLooks() {
    for hint in [true, false] {
      let mpv = MpvRig()
      var request = SkyOpenRequest.dash()
      request.source.isLiveHint = hint
      mpv.load(request)
      let plan = MpvBufferPlan(request.budget, isDash: true, isLive: hint)
      XCTAssertEqual(mpv.port.loads[0].options["cache-secs"], plan.options["cache-secs"])
      mpv.port.takes()
      mpv.port.starts()
      mpv.port.opens(length: 24)
      XCTAssertEqual(mpv.reading?.snapshot.isLive, hint)
      mpv.port.shows(at: 0, ahead: 24)
      mpv.port.answerAll()
      mpv.clock.run(1)
      mpv.port.answerAll()
      XCTAssertEqual(mpv.backend.reading().snapshot.isLive, hint)
    }
  }

  // MARK: settings

  func testHowLongMpvWaitsForDataChangesWithTheFirstPicture() {
    let mpv = MpvRig()
    var request = SkyOpenRequest.dash()
    request.budget.startBufferMs = 1000
    request.budget.afterRebufferMs = 3000
    mpv.load(request)
    XCTAssertEqual(mpv.port.loads[0].options["cache-pause-wait"], "1.000")
    mpv.port.takes()
    mpv.port.starts()
    mpv.port.opens()
    mpv.port.shows(at: 0)
    XCTAssertEqual(mpv.port.asked.last, "cache-pause-wait=3.000")
    mpv.seek(to: 300, number: 1)
    XCTAssertEqual(mpv.port.asked.suffix(2), ["cache-pause-wait=1.000", "seek 300.000 absolute+exact"])
    mpv.port.seeksOff()
    mpv.port.shows(at: 300)
    XCTAssertEqual(mpv.port.asked.last, "cache-pause-wait=3.000")
    mpv.port.forget()
    mpv.port.say(values: ["paused-for-cache": .flag(true), "core-idle": .flag(true)])
    mpv.port.say(values: ["paused-for-cache": .flag(false), "core-idle": .flag(false)])
    XCTAssertEqual(mpv.port.asked, [])
  }

  func testASettingIsToldOnceAndOutlivesTheFilm() {
    let mpv = MpvRig()
    var settings = SkySettings()
    settings.rate = 1.5
    settings.volume = 0.5
    mpv.load(.dash(), settings)
    XCTAssertEqual(mpv.port.asked, ["speed=1.5", "volume=79.37", "loadfile"], "mpv cubes the volume")
    mpv.port.forget()
    mpv.backend.apply(settings)
    mpv.load(.dash(), settings)
    XCTAssertEqual(mpv.port.asked, ["loadfile"])
    settings.volume = 2
    mpv.backend.apply(settings)
    XCTAssertEqual(mpv.port.asked.last, "volume=125.99")
    settings = SkySettings()
    mpv.backend.apply(settings)
    XCTAssertEqual(mpv.port.asked.suffix(2), ["speed=1.0", "volume=100.00"])
  }

  /// On an iPhone two or three seconds of sound wait in the system's queue, made for the old speed. mpv counts them at the
  /// new one: its place is wrong, and the picture stands until they are through.
  func testANewSpeedThrowsTheQueuedSoundAway() {
    let mpv = MpvRig()
    mpv.stage.queuesSound = true
    var settings = SkySettings()
    settings.rate = 1.5
    mpv.load(.dash(), settings)
    XCTAssertEqual(mpv.port.asked, ["speed=1.5", "loadfile"], "nothing waits yet")
    mpv.port.takes()
    mpv.port.starts()
    mpv.port.opens()
    mpv.port.shows(at: 0)
    mpv.forget()

    mpv.port.stands(at: 40.2)
    settings.rate = 2
    mpv.backend.apply(settings)
    XCTAssertEqual(mpv.port.asked, ["speed=2.0", "seek 40.200 absolute+exact"], "to where it is now")
    mpv.port.seeksOff()
    mpv.port.shows(at: 40.2)
    XCTAssertEqual(mpv.told, [], "nobody has sought")
    mpv.port.forget()
    settings.volume = 0.5
    mpv.backend.apply(settings)
    XCTAssertEqual(mpv.port.asked, ["volume=79.37"])

    // Somebody's seek is on its way: it goes there once more, and lands once.
    mpv.port.forget()
    mpv.seek(to: 300, number: 1)
    mpv.port.seeksOff()
    settings.rate = 1
    mpv.backend.apply(settings)
    XCTAssertEqual(
      mpv.port.asked.filter { !$0.hasPrefix("cache") },
      ["seek 300.000 absolute+exact", "speed=1.0", "seek 300.000 absolute+exact"])
    mpv.port.seeksOff()
    mpv.port.shows(at: 300)
    XCTAssertEqual(mpv.told, ["seek 1 is over"])
  }

  /// Nobody has sought, and hardly anything stands still. A watch party that hears "it waits" takes the speed back at
  /// once, and the film would never come into step.
  func testFetchingTheSoundAnewIsNoWait() {
    func change(isPaused: Bool = false) -> MpvRig {
      let mpv = MpvRig()
      mpv.stage.queuesSound = true
      mpv.play(.dash(), at: 40)
      if isPaused {
        mpv.backend.pause()
        mpv.port.say(values: ["pause": .flag(true), "core-idle": .flag(true)])
      }
      var settings = SkySettings()
      settings.rate = 1.08
      mpv.backend.apply(settings)
      mpv.port.seeksOff()
      return mpv
    }
    let mpv = change()
    XCTAssertEqual(mpv.backend.reading().phase, .playing)
    // It has landed, and its values come a moment later.
    mpv.port.say(.shows)
    XCTAssertEqual(mpv.backend.reading().phase, .playing)
    mpv.port.shows(at: 40)
    XCTAssertEqual(mpv.backend.reading().phase, .playing)
    XCTAssertEqual(change(isPaused: true).backend.reading().phase, .paused)

    let long = change()
    long.clock.run(1)
    XCTAssertEqual(long.backend.reading().phase, .seeking, "it takes longer than a moment")
    let empty = change()
    empty.port.say(values: ["paused-for-cache": .flag(true)])
    XCTAssertEqual(empty.backend.reading().phase, .rebuffering, "nothing is loaded there")
    let sought = change()
    sought.seek(to: 300, number: 1)
    sought.port.seeksOff()
    XCTAssertEqual(sought.backend.reading().phase, .seeking, "somebody has")
  }

  func testANewSpeedMovesNothingWhereNoSoundWaits() {
    for hasQueue in [true, false] {
      let mpv = MpvRig()
      mpv.stage.queuesSound = hasQueue
      mpv.play(.dash())
      mpv.port.forget()
      var settings = SkySettings()
      settings.rate = 2
      if hasQueue { mpv.port.ends(at: 600) }
      mpv.backend.apply(settings)
      XCTAssertEqual(mpv.port.asked, ["speed=2.0"], hasQueue ? "at its end" : "on a Mac")
    }
  }

  func testEachSettingGoesToMpvInItsOwnWords() {
    let mpv = MpvRig()
    mpv.play(.dash())
    mpv.port.forget()
    var settings = SkySettings()
    settings.audioDelayMs = -250
    settings.subtitleDelayMs = 1_500
    settings.subtitleInset = 0.2
    mpv.backend.apply(settings)
    XCTAssertEqual(
      mpv.port.asked, ["audio-delay=-0.250", "sub-delay=1.500", "secondary-sub-delay=1.500", "sub-pos=80.0"])
    mpv.port.forget()
    settings.options.decoderMode = .hwOnly
    settings.options.deinterlace = .off
    mpv.backend.apply(settings)
    XCTAssertEqual(mpv.port.asked, ["deinterlace=no", "hwdec-software-fallback=no"], "only what is new")
    mpv.port.forget()
    settings.options.decoderMode = .swPlusHw
    mpv.backend.apply(settings)
    XCTAssertEqual(mpv.port.asked, ["hwdec-software-fallback=3", "hwdec=no"], "one of the two decoders may always")
  }

  func testWithoutAHardwareDecoderNobodyAsksForOne() {
    let stage = ScriptedStage()
    stage.hasHardwareDecoder = false
    let port = ScriptedMpv()
    let backend = MpvBackend(port: port, stage: stage, subtitles: ScriptedFiles(), system: HandClock())
    var settings = SkySettings()
    settings.options.decoderMode = .hwOnly
    backend.apply(settings)
    XCTAssertEqual(port.asked, [])
  }

  // MARK: scrubbing and single pictures

  func testWhileTheViewerDragsOnePictureComesAfterAnother() {
    let mpv = MpvRig()
    mpv.play(.dash(), at: 50)
    mpv.forget()
    mpv.backend.setScrubbing(true)
    mpv.seek(to: 100, number: 1)
    mpv.port.seeksOff()
    mpv.seek(to: 200, number: 2)
    mpv.seek(to: 300, number: 3)
    XCTAssertEqual(mpv.port.asked, ["seek 100.000 absolute+keyframes"], "a new one would take its picture away")
    XCTAssertEqual(mpv.told, ["seek 1 is over", "seek 2 is over"])
    mpv.port.shows(at: 98)
    XCTAssertEqual(mpv.port.asked.last, "seek 300.000 absolute+keyframes", "the newest")
    mpv.port.seeksOff()
    mpv.port.shows(at: 296)
    XCTAssertEqual(mpv.told.last, "seek 3 is over")
    XCTAssertEqual(mpv.port.asked.count, 2)

    mpv.backend.setScrubbing(false)
    XCTAssertEqual(mpv.port.asked.last, "seek 300.000 absolute+exact")
    mpv.port.seeksOff()
    mpv.port.shows(at: 300)
    XCTAssertEqual(mpv.told.count, 3, "nobody asked for that one by a number")
    mpv.seek(to: 20, number: 4)
    XCTAssertEqual(mpv.port.asked.last, "seek 20.000 absolute+exact")
  }

  func testTheLastPlaceIsExactAlsoWhereItsKeyFrameNeverCame() {
    let mpv = MpvRig()
    mpv.play(.dash(), at: 50)
    mpv.forget()
    mpv.backend.setScrubbing(true)
    mpv.seek(to: 100, number: 1)
    mpv.port.seeksOff()
    mpv.seek(to: 200, number: 2)
    mpv.backend.setScrubbing(false)
    XCTAssertEqual(mpv.port.asked.last, "seek 200.000 absolute+exact")
    mpv.port.shows(at: 98)
    XCTAssertEqual(mpv.told, ["seek 1 is over"], "that is the picture of the first")
    mpv.port.seeksOff()
    mpv.port.shows(at: 200)
    XCTAssertEqual(mpv.told, ["seek 1 is over", "seek 2 is over"])
    XCTAssertEqual(mpv.port.asked.count, 2)
  }

  func testADragThatWentNowhereLeavesTheFilmWhereItIs() {
    let mpv = MpvRig()
    mpv.play(.dash(), at: 50)
    mpv.forget()
    mpv.backend.setScrubbing(true)
    mpv.backend.setScrubbing(false)
    XCTAssertEqual(mpv.port.asked, [])
  }

  func testADragGoesOnWhereMpvLosesASeek() {
    let mpv = MpvRig()
    mpv.play(.dash(), at: 50)
    mpv.forget()
    mpv.backend.setScrubbing(true)
    mpv.seek(to: 100, number: 1)
    mpv.port.answers("seek")
    mpv.seek(to: 200, number: 2)
    mpv.run(1.25)
    XCTAssertEqual(mpv.port.asked.last, "seek 200.000 absolute+keyframes")
    mpv.port.answers("seek", error: -12)
    XCTAssertEqual(mpv.told.last, "seek 2 is over")
  }

  func testTheNextFilmBeginsWithoutADrag() {
    let mpv = MpvRig()
    mpv.play(.dash(), at: 50)
    mpv.backend.setScrubbing(true)
    mpv.seek(to: 100, number: 1)
    mpv.play(.dash(), at: 0)
    mpv.forget()
    mpv.backend.setScrubbing(false)
    XCTAssertEqual(mpv.port.asked, [])
    mpv.seek(to: 20, number: 2)
    XCTAssertEqual(mpv.port.asked, ["seek 20.000 absolute+exact"])
  }

  func testAStepShowsOnePictureAndStands() {
    let mpv = MpvRig()
    mpv.play(.dash(), at: 50)
    mpv.forget()
    mpv.backend.frameStep(backward: false)
    XCTAssertEqual(mpv.port.asked, ["pause=yes", "frame-step"])
    XCTAssertEqual(mpv.backend.reading().snapshot.paused, true)
    mpv.port.say(values: ["pause": .flag(false)])
    XCTAssertEqual(mpv.reading?.phase, .paused, "for that one picture mpv plays")
    mpv.port.say(values: ["pause": .flag(true)])
    mpv.backend.frameStep(backward: true)
    XCTAssertEqual(mpv.port.asked.suffix(1), ["frame-back-step"])
    XCTAssertEqual(mpv.told, [], "it was the player who asked for it")
  }

  /// mpv counts the pictures of its steps, and pauses by itself behind the last one. Only a pause takes that back.
  func testAPlayRightBehindAStepPlaysOn() {
    let mpv = MpvRig()
    mpv.play(.dash(), at: 50)
    mpv.backend.frameStep(backward: false)
    mpv.port.forget()
    mpv.backend.play()
    XCTAssertEqual(mpv.port.asked, ["pause=yes", "pause=no"])
    mpv.port.forget()
    mpv.backend.pause()
    mpv.backend.play()
    XCTAssertEqual(mpv.port.asked, ["pause=yes", "pause=no"], "once is enough")

    mpv.backend.frameStep(backward: false)
    mpv.play(.dash(), at: 0)
    mpv.port.forget()
    mpv.backend.play()
    XCTAssertEqual(mpv.port.asked, ["pause=no"], "that was the film before")
  }

  // MARK: size and numbers

  func testTheSizeIsThatOfThePictureAsItShows() {
    let mpv = MpvRig()
    mpv.play(.dash())
    XCTAssertNil(mpv.reading?.snapshot.videoWidth)
    mpv.port.say(values: ["video-params/dw": 1920, "video-params/dh": 800, "video-params/rotate": 0])
    XCTAssertEqual(mpv.reading?.snapshot.videoWidth, 1920)
    XCTAssertEqual(mpv.reading?.snapshot.videoHeight, 800)
    mpv.port.say(values: ["video-params/rotate": 270])
    XCTAssertEqual(mpv.reading?.snapshot.videoWidth, 800, "it stands on its side")
    XCTAssertEqual(mpv.reading?.snapshot.videoHeight, 1920)
    mpv.port.say(values: ["video-params/dw": nil, "video-params/dh": nil, "video-params/rotate": nil])
    XCTAssertEqual(mpv.reading?.snapshot.videoWidth, 800, "between two qualities there is none for a moment")
    mpv.load(.dash())
    XCTAssertNil(mpv.backend.reading().snapshot.videoWidth)
  }

  func testTheNumbersAreMpvsLastOnes() {
    let mpv = MpvRig()
    mpv.port.tracks = [.row("video", 1, selected: true, ["decoder": "hevc"]), .row("audio", 1, ["decoder": "aac"])]
    XCTAssertEqual(mpv.backend.stats(), SkyStats(route: .mpv))
    XCTAssertEqual(mpv.port.asked, [], "there is nothing to ask for")
    mpv.play(.dash())
    mpv.port.forget()
    mpv.stage.picturesShown = 321
    _ = mpv.backend.stats()
    XCTAssertEqual(mpv.port.asked, ["video-bitrate?", "audio-bitrate?", "file-size?"])
    mpv.port.values.merge([
      "video-bitrate": 4_000_000.4, "audio-bitrate": .number(.nan), "hwdec-current": "videotoolbox",
      "frame-drop-count": 2, "decoder-frame-drop-count": 1, "video-params/gamma": "pq",
      "demuxer-cache-state": ["total-bytes": 5_000_000, "raw-input-rate": 1_500_000],
    ]) { $1 }
    mpv.port.answerAll()
    XCTAssertEqual(
      mpv.backend.stats(),
      SkyStats(
        route: .mpv, droppedFrames: 3, renderedFrames: 321, videoDecoder: "hevc", audioDecoder: "aac",
        hardwareVideo: true, videoBitrate: 4_000_000, bufferedBytes: 5_000_000,
        extra: [
          "gamma": "pq", "cache-speed": "12.0 Mbit/s", "networkBytesPerSecond": "1500000",
          "filmBitsPerSecond": "4000000",
        ]))
  }

  func testTheSurfaceGoesToTheStage() {
    let mpv = MpvRig()
    final class Surface: PlayerSurface { func show(still: (any PictureStill)?) {} }
    mpv.backend.attach(to: Surface())
    mpv.backend.attach(to: nil)
    XCTAssertEqual(mpv.stage.asked, ["attach", "attach nothing"])
  }
}
