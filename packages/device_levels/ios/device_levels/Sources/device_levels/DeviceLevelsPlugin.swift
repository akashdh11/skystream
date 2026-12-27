import Flutter

/// The device's media volume and the screen's brightness, for the player's swipes.
public class DeviceLevelsPlugin: NSObject, FlutterPlugin {
  private let volume = DeviceVolume()

  public static func register(with registrar: FlutterPluginRegistrar) {
    let messenger = registrar.messenger()
    let instance = DeviceLevelsPlugin()
    let channel = FlutterMethodChannel(name: "device_levels", binaryMessenger: messenger)
    registrar.addMethodCallDelegate(instance, channel: channel)
    let volumeEvents = FlutterEventChannel(name: "device_levels/volume", binaryMessenger: messenger)
    volumeEvents.setStreamHandler(instance.volume)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let arguments = call.arguments as? [String: Any] ?? [:]
    let level = (arguments["level"] as? NSNumber)?.doubleValue
    switch call.method {
    case "getSystemVolume":
      DeviceVolume.read { level in
        result(level)
      }
    case "setSystemVolume":
      guard let level = level else {
        result(FlutterError(code: "invalid_args", message: "A level is required.", details: nil))
        return
      }
      DeviceVolume.setLevel(level)
      // The system slider takes any level.
      result(min(max(level, 0), 1))
    case "setPlayerShown":
      DeviceVolume.setPlayerShown(arguments["shown"] as? Bool ?? false)
      result(nil)
    case "isSystemVolumeFixed":
      result(false)
    case "getScreenBrightness":
      result(ScreenBrightness.shared.level())
    case "setScreenBrightness":
      guard let level = level else {
        result(FlutterError(code: "invalid_args", message: "A level is required.", details: nil))
        return
      }
      ScreenBrightness.shared.set(level)
      result(nil)
    case "resetScreenBrightness":
      ScreenBrightness.shared.reset()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}
