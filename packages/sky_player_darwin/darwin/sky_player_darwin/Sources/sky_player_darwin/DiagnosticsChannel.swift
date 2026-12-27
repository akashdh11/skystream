#if DEBUG
  import AVFoundation
  import AVKit
  import AetherEngine
  import MediaPlayer
  #if os(iOS)
    import Flutter
  #elseif os(macOS)
    import FlutterMacOS
  #endif
  import SkyPlayerCore
  #if os(iOS)
    import UIKit
  #endif

  /// `dev.akash.skyplayer/diagnostics`: what the tests on a device ask and set beside the player's own calls. Only a
  /// debug build has it.
  @MainActor
  final class DiagnosticsChannel {
    private let channel: FlutterMethodChannel
    private let registry: PlayerRegistry
    private let outbox: any PlayerOutbox
    private let pictures = PictureWatch()

    init(messenger: FlutterBinaryMessenger, registry: PlayerRegistry, outbox: any PlayerOutbox) {
      self.registry = registry
      self.outbox = outbox
      channel = FlutterMethodChannel(name: "dev.akash.skyplayer/diagnostics", binaryMessenger: messenger)
      channel.setMethodCallHandler { [weak self] call, result in
        MainActor.assumeIsolated { self?.handle(call, result) }
      }
    }

    private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
      // mpv may take its time, so it isn't asked on the main thread.
      if call.method == "mpvInfo" { return askMpv(result) }
      if call.method == "countInLog" { return countInLog(call, result) }
      if call.method == "textsInAVPlayer" { return askForTexts(call, result) }
      do {
        result(try answer(call))
      } catch {
        result(Self.failure(error))
      }
    }

    private func answer(_ call: FlutterMethodCall) throws -> Any? {
      switch call.method {
      case "ffmpegLine":
        _ = try AetherHost.shared.engine()
        return AetherHost.ffmpegLine
      case "setFacts":
        registry.facts = try facts(call.arguments as? [String: Any] ?? [:])
      case "sendAllToMpv":
        registry.sendsAllToMpv = try argument(of: call)
      case "relayAll":
        AetherBackend.relaysAll = try argument(of: call)
      case "watchPictures":
        pictures.start()
      case "pictures":
        return pictures.stop()
      #if os(iOS)
        case "call":
          // AetherEngine hears it too, and believes it.
          let isComing: Bool = try argument(of: call)
          let type = isComing ? AVAudioSession.InterruptionType.began : .ended
          NotificationCenter.default.post(
            name: AVAudioSession.interruptionNotification, object: AVAudioSession.sharedInstance(),
            userInfo: [
              AVAudioSessionInterruptionTypeKey: type.rawValue,
              AVAudioSessionInterruptionOptionKey: AVAudioSession.InterruptionOptions.shouldResume.rawValue,
            ])
        case "away":
          // UIKit's own words, which AetherEngine and Flutter believe too. The app stays where it is.
          let words =
            try argument(of: call)
            ? [UIApplication.didEnterBackgroundNotification]
            : [UIApplication.willEnterForegroundNotification, UIApplication.didBecomeActiveNotification]
          for word in words { NotificationCenter.default.post(name: word, object: UIApplication.shared) }
      #endif
      case "drawnSubtitles":
        return SubtitleLayerView.newest.map(drawn) ?? []
      case "outsideSubtitles":
        if case .selected = try AetherHost.shared.engine().nativeSubtitleSelectionState { return true }
        return false
      case "windowInk":
        return try windowInk()
      case "offersPip":
        return AVPictureInPictureController.isPictureInPictureSupported()
      case "leavePip":
        PipWindow.newest?.leave()
      case "skip":
        let way = CMTime(seconds: try argument(of: call), preferredTimescale: 600)
        guard let player = try AetherHost.shared.engine().currentAVPlayer else { return false }
        player.seek(to: player.currentTime() + way)
      #if os(macOS)
        case "restorePip":
          PipWindow.newest?.pressRestore()
        case "sleep":
          // The system's own words, said in this app alone. The Mac stays awake.
          let word = try argument(of: call) ? NSWorkspace.willSleepNotification : NSWorkspace.didWakeNotification
          NSWorkspace.shared.notificationCenter.post(name: word, object: NSWorkspace.shared)
        case "hideApp":
          NSApp.hide(nil)
        case "minimiseWindow":
          // One without a title bar doesn't go for `performMiniaturize`.
          NSApp.windows.first(where: \.canBecomeMain)?.miniaturize(nil)
        case "goBehind":
          NSApp.hide(nil)
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { NSApp.unhideWithoutActivation() }
        case "isInFront":
          let isSeen = NSApp.windows.contains { $0.canBecomeMain && $0.isVisible && !$0.isMiniaturized }
          return isSeen && NSApp.isActive
        case "isMacInUse":
          let any = CGEventType(rawValue: ~0) ?? .null
          return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: any) < 20
      #endif
      case "leaveFree":
        LoadOptions.bytesLeftFree = (call.arguments as? Int) ?? AetherBufferPlan.bytesLeftFree
      case "press":
        try press(argument(of: call))
      case "controls":
        return try controls()
      case "remains":
        let modules = ["AetherEngine", "SkyPlayerCore", "sky_player_darwin"]
        let objects = Remains.objects { name in
          ["AVPlayer", "AVPlayerItem"].contains(name) || modules.contains(where: name.contains)
        }
        return ["objects": objects, "sockets": Remains.sockets(), "threads": Remains.threads()]
      case "memory":
        return Remains.memory()
      case "lowMemory":
        registry.memoryIsShort()
      case "written":
        return Remains.written()
      case "temporaryFolder":
        return NSTemporaryDirectory()
      case "sendExamples":
        return MessageExamples.send(to: outbox, for: try argument(of: call))
      case "read":
        let message: FlutterStandardTypedData = try argument(of: call)
        return MessageExamples.read(message.data)
      default:
        return FlutterMethodNotImplemented
      }
      return true
    }

    /// For each picture its place in the view, and how much of it isn't clear, all in fractions.
    private func drawn(on view: SubtitleLayerView) -> [[Double]] {
      view.shown.map { image, place in
        var share = UInt8(0)
        let pixel = CGContext(
          data: &share, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 1, space: CGColorSpaceCreateDeviceGray(),
          bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue)
        pixel?.interpolationQuality = .high
        pixel?.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let size = view.bounds.size
        return [
          place.minX / size.width, place.minY / size.height, place.width / size.width, place.height / size.height,
          Double(share) / 255,
        ]
      }
    }

    /// How many points are white where a line stands, in the picture that AetherEngine's software route shows. The layer
    /// hands it out only while the film stands.
    private func windowInk() throws -> Int? {
      let layer = try AetherHost.shared.engine().softwarePiPSource?.layer
      guard let picture = layer.flatMap({ LayerStill(of: $0, size: nil) })?.image else { return nil }
      let (width, height) = (picture.width, picture.height)
      var points = [UInt8](repeating: 0, count: width * height * 4)
      let page = CGContext(
        data: &points, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
      page?.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
      let lowest = stride(from: width * (height * 4 / 5) * 4, to: points.count, by: 4)
      return lowest.count { points[$0] > 230 && points[$0 + 1] > 230 && points[$0 + 2] > 230 }
    }

    /// Right behind the system's own buttons: nobody but the system can press those.
    private func press(_ button: [String: Any]) throws {
      let by = button["by"] as? Double ?? 0
      let command: NowPlayingRemoteCommand? =
        switch button["name"] as? String {
        case "play": .play
        case "pause": .pause
        case "toggle": .togglePlayPause
        case "skip": .skip(seconds: by)
        case "seek": .changePosition(to: by)
        case "next": .nextTrack
        case "previous": .previousTrack
        default: nil
        }
      guard let command else { return }
      if let card = SystemCard.shown { return card.press(SkyPress(command)) }
      _ = try AetherHost.shared.engine().nowPlayingCommandInterceptor?(command)
    }

    /// What the system has been told, and the buttons that it may offer.
    private func controls() throws -> [String: Any] {
      let engine = try AetherHost.shared.engine()
      var words = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
      var commands = MPRemoteCommandCenter.shared()
      #if os(iOS)
        // AVPlayer's routes have a session of their own, which adds the place and the speed by itself.
        if let session = engine.videoNowPlayingSession, let item = engine.currentAVPlayerItem {
          words = item.nowPlayingInfo ?? [:]
          commands = session.remoteCommandCenter
        }
      #endif
      let buttons: [(String, MPRemoteCommand)] = [
        ("play", commands.playCommand), ("pause", commands.pauseCommand),
        ("next", commands.nextTrackCommand), ("previous", commands.previousTrackCommand),
        ("skip", commands.skipForwardCommand), ("seek", commands.changePlaybackPositionCommand),
      ]
      var answer: [String: Any] = ["buttons": buttons.filter(\.1.isEnabled).map(\.0)]
      answer["title"] = words[MPMediaItemPropertyTitle] as? String
      answer["subtitle"] = words[MPMediaItemPropertyArtist] as? String
      answer["elapsed"] = words[MPNowPlayingInfoPropertyElapsedPlaybackTime] as? Double
      answer["rate"] = words[MPNowPlayingInfoPropertyPlaybackRate] as? Double
      answer["length"] = words[MPMediaItemPropertyPlaybackDuration] as? Double
      let artwork = words[MPMediaItemPropertyArtwork] as? MPMediaItemArtwork
      answer["artworkWidth"] = artwork.map { Int($0.bounds.width) }
      return answer
    }

    /// The log holds thousands of lines, so nobody reads it on the main thread.
    private func countInLog(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
      let words = call.arguments as? [String] ?? []
      Task { @MainActor in
        do {
          result(try await Task.detached { try OwnLog.count(words) }.value)
        } catch {
          result(Self.failure(error))
        }
      }
    }

    /// The texts of AVPlayer's item, as it says them itself. With a place, that one is put on first: the system's own
    /// settings for captions do so too.
    private func askForTexts(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
      Task { @MainActor in
        guard let item = try? AetherHost.shared.engine().currentAVPlayerItem,
          let group = try? await item.asset.loadMediaSelectionGroup(for: .legible)
        else { return result(["offered": [String]()]) }
        if let place = call.arguments as? Int, group.options.indices.contains(place) {
          item.select(group.options[place], in: group)
        }
        let on = item.currentMediaSelection.selectedMediaOption(in: group)
        var answer: [String: Any] = ["offered": group.options.map(\.displayName)]
        answer["on"] = on.flatMap { group.options.firstIndex(of: $0) }
        result(answer)
      }
    }

    private func askMpv(_ result: @escaping FlutterResult) {
      Task { @MainActor in
        do {
          result(try await Task.detached { try MpvCore.versions() }.value)
        } catch {
          result(Self.failure(error))
        }
      }
    }

    /// This build's own facts, with those of `changes` in their place.
    private func facts(_ changes: [String: Any]) throws -> SkyBuildFacts {
      var facts = SkyBuildFacts.ofThisBuild()
      facts.displaySupportsHdr = AVPlayer.eligibleForHDRPlayback
      for (name, value) in changes {
        switch (name, value) {
        case ("mpvFfmpegVersion", let it as String): facts.mpvFfmpegVersion = it
        case ("mpvHasCompressor", let it as Bool): facts.mpvHasCompressor = it
        case ("bypassSendsAllHeaders", let it as Bool): facts.bypassSendsAllHeaders = it
        case ("bypassSubtitleDelay", let it as Bool): facts.bypassSubtitleDelay = it
        case ("bypassHidesText", let it as Bool): facts.bypassHidesText = it
        case ("mpvPipOnMac", let it as Bool): facts.mpvPipOnMac = it
        case ("displaySupportsHdr", let it as Bool): facts.displaySupportsHdr = it
        default: throw WrongArgument(name: name)
        }
      }
      return facts
    }

    private struct WrongArgument: Error { let name: String }

    private func argument<T>(of call: FlutterMethodCall) throws -> T {
      guard let it = call.arguments as? T else { throw WrongArgument(name: call.method) }
      return it
    }

    private static func failure(_ error: Error) -> FlutterError {
      FlutterError(code: "diagnostics", message: "\(error)", details: nil)
    }
  }
#endif
