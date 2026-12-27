#if DEBUG
  #if os(iOS)
    import Flutter
  #elseif os(macOS)
    import FlutterMacOS
  #endif
  import Foundation

  /// `dev.akash.skyplayer/gate`: how example/integration_test/gate_test.dart plays with AetherEngine and libmpv side by
  /// side in one process. The app never calls it.
  @MainActor
  final class GateChannel {
    private let channel: FlutterMethodChannel
    private let aether = AetherGate()
    private let mpv = MpvGate()

    init(messenger: FlutterBinaryMessenger) {
      channel = FlutterMethodChannel(name: "dev.akash.skyplayer/gate", binaryMessenger: messenger)
      channel.setMethodCallHandler { [weak self] call, result in
        Task { @MainActor in
          do {
            result(try await self?.answer(call))
          } catch {
            result(FlutterError(code: "gate", message: "\(error)", details: nil))
          }
        }
      }
    }

    private func answer(_ call: FlutterMethodCall) async throws -> Any? {
      switch call.method {
      case "alive":
        return ["aether": AetherHost.shared.isMade, "mpv": mpv.isMade]
      case "makeMpv":
        try await mpv.make()
      case "playAether":
        try await aether.play(try url(in: call), software: false)
      case "playAetherInSoftware":
        try await aether.play(try url(in: call), software: true)
      case "playMpv":
        try await mpv.play(try url(in: call))
      case "sample":
        return ["aether": try aether.sample(), "mpv": try await mpv.sample()]
      case "stopAether":
        try aether.stop()
      case "stopMpv":
        try await mpv.stop()
      case "classes":
        return AppClasses.report()
      default:
        return FlutterMethodNotImplemented
      }
      return nil
    }

    private func url(in call: FlutterMethodCall) throws -> URL {
      guard let text = call.arguments as? String, let url = URL(string: text) else {
        throw URLError(.badURL)
      }
      return url
    }
  }
#endif
