import Cocoa
import FlutterMacOS
import IOKit.ps

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    SpokenFields.mend()
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    // Enforce a sensible minimum content size so the user can't drag the
    // window down to a zero-pixel slit (audit H12). 800×600 covers the
    // smallest layout we ship — sidebar + content row stays usable.
    self.contentMinSize = NSSize(width: 800, height: 600)

    RegisterGeneratedPlugins(registry: flutterViewController)
    Nearby.register(with: flutterViewController.engine.binaryMessenger)

    // What the player sizes its read-ahead from (lib/core/providers/device_memory.dart).
    let memoryChannel = FlutterMethodChannel(
      name: "dev.akash.skystream/device_memory",
      binaryMessenger: flutterViewController.engine.binaryMessenger)
    memoryChannel.setMethodCallHandler { call, result in
      guard call.method == "read" else {
        result(FlutterMethodNotImplemented)
        return
      }
      result(MainFlutterWindow.memoryReading())
    }

    // How much room the drive of a folder has, and how large one file may be
    // there (lib/common/downloads/free_space.dart).
    let storageChannel = FlutterMethodChannel(
      name: "skystream/storage",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    storageChannel.setMethodCallHandler { call, result in
      guard call.method == "room", let folder = call.arguments as? String else {
        result(FlutterMethodNotImplemented)
        return
      }
      // Off the main queue: a drive that has gone can hold the answer up.
      DispatchQueue.global(qos: .userInitiated).async {
        let room = MainFlutterWindow.room(of: folder)
        DispatchQueue.main.async { result(room) }
      }
    }

    // Keeps the Mac from going to sleep by itself while a download runs
    // (lib/app/desktop/awake.dart).
    let awakeChannel = FlutterMethodChannel(
      name: "skystream/awake",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    let awake = Awake()
    awakeChannel.setMethodCallHandler { call, result in
      switch (call.method, call.arguments) {
      case ("hold", let lowest as Int):
        awake.hold(lowestBattery: lowest)
        result(nil)
      case ("release", _):
        awake.release()
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    // Whether VoiceOver runs and whether less motion is wanted, which the engine
    // doesn't pass on (lib/app/desktop/system_access.dart).
    FlutterEventChannel(
      name: "skystream/accessibility",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    ).setStreamHandler(Accessibility(EarlyReader()))

    super.awakeFromNib()
  }

  /// Installed memory, and what macOS can hand this app now: free pages plus
  /// the inactive, purgeable and speculative ones it reclaims on demand.
  private static func memoryReading() -> [String: Any] {
    var reading: [String: Any] = [
      "totalMb": Int(ProcessInfo.processInfo.physicalMemory / 1_048_576),
      "lowRam": false,
    ]
    var stats = vm_statistics64()
    var count = mach_msg_type_number_t(
      MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
    let status = withUnsafeMutablePointer(to: &stats) {
      $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
        host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
      }
    }
    if status == KERN_SUCCESS {
      let pages = UInt64(stats.free_count) + UInt64(stats.inactive_count)
        + UInt64(stats.purgeable_count) + UInt64(stats.speculative_count)
      reading["freeMb"] = Int(pages * UInt64(vm_kernel_page_size) / 1_048_576)
    }
    return reading
  }

  /// What may still be written on the drive of `folder`, and how large one file
  /// may be there. The room that the system makes for something important counts
  /// what it can clear away. A drive that isn't its own has no such number and
  /// says 0, so the larger of the two is the answer. One that doesn't even tell
  /// how large it is, as some folders of other computers, isn't full: nothing is
  /// known of it.
  private static func room(of folder: String) -> [String: Any] {
    let keys: Set<URLResourceKey> = [
      .volumeAvailableCapacityKey,
      .volumeAvailableCapacityForImportantUsageKey,
      .volumeMaximumFileSizeKey,
      .volumeTotalCapacityKey,
    ]
    guard
      let values = try? URL(fileURLWithPath: folder, isDirectory: true)
        .resourceValues(forKeys: keys)
    else { return [:] }
    var room: [String: Any] = [:]
    let plain = values.volumeAvailableCapacity.map { Int64($0) }
    let important = values.volumeAvailableCapacityForImportantUsage
    if values.volumeTotalCapacity != 0,
      let free = [plain, important].compactMap({ $0 }).max()
    {
      room["free"] = free
    }
    if let largest = values.volumeMaximumFileSize, largest > 0 {
      room["largestFile"] = Int64(largest)
    }
    return room
  }
}

/// While it holds, the Mac doesn't go to sleep by itself and doesn't slow the app
/// down behind other windows. The screen may go dark.
private final class Awake {
  private var activity: NSObjectProtocol?

  /// Lets go instead when the Mac runs on a battery with less than
  /// `lowestBattery` percent.
  func hold(lowestBattery: Int) {
    if let left = Awake.batteryLeft(), left < lowestBattery { return release() }
    guard activity == nil else { return }
    activity = ProcessInfo.processInfo.beginActivity(
      options: [.userInitiated, .idleSystemSleepDisabled],
      reason: "Downloading")
  }

  func release() {
    if let activity { ProcessInfo.processInfo.endActivity(activity) }
    activity = nil
  }

  /// How full the battery is, in percent, or nil when the Mac doesn't run on it.
  private static func batteryLeft() -> Int? {
    guard
      let all = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
      let source = IOPSGetProvidingPowerSourceType(all)?.takeUnretainedValue(),
      source as String == kIOPMBatteryPowerKey,
      let list = IOPSCopyPowerSourcesList(all)?.takeRetainedValue() as? [CFTypeRef]
    else { return nil }
    for one in list {
      let said = IOPSGetPowerSourceDescription(all, one)?.takeUnretainedValue()
      guard
        let said = said as? [String: Any],
        said[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
        let now = said[kIOPSCurrentCapacityKey] as? Int,
        let full = said[kIOPSMaxCapacityKey] as? Int, full > 0
      else { continue }
      return now * 100 / full
    }
    return nil
  }
}

/// Keeps a hidden text from a screen reader, which Flutter's Mac engine doesn't.
///
/// With accessibility on, the engine gives a field a native one, writes into it
/// what is typed, and macOS reads that out: a password too, letter by letter
/// (`updateTextAndSelection` in FlutterTextInputPlugin.mm). It also keeps writing
/// into the field that was typed in before, its `client`, until the new one has
/// its first letters; until then a reader hears of the input itself. So here a
/// hidden field's text is written as dots, the input and the native field say that
/// it is a password's, and a field whose connection closes is let go. One that can
/// hide its text goes with dots, also where its eye was open: it closes only
/// afterwards, and the engine isn't told.
///
/// A later engine without these methods is left alone;
/// test/platform/mac_spoken_fields_test.dart says so when Flutter is updated.
private enum SpokenFields {
  private typealias Call = @convention(c) (NSTextView, Selector, FlutterMethodCall, AnyObject) -> Void
  private typealias Write = @convention(c) (NSTextView, Selector) -> Void
  private typealias Take = @convention(c) (NSTextView, Selector, NSTextField?) -> Void

  /// Whether the field that is typed in hides its text now, and whether it can.
  private static var hidden = false
  private static var canHide = false

  /// The native field that is typed in, if it can hide its text.
  private static weak var secret: NSTextField?

  static func mend() {
    let call = NSSelectorFromString("handleMethodCall:result:")
    let write = NSSelectorFromString("updateTextAndSelection")
    let take = NSSelectorFromString("setClient:")
    guard
      let input = NSClassFromString("FlutterTextInputPlugin") as? NSTextView.Type,
      let calls = class_getInstanceMethod(input, call),
      let writes = class_getInstanceMethod(input, write),
      let takes = class_getInstanceMethod(input, take),
      input.instancesRespond(to: NSSelectorFromString("client"))
    else { return }

    let writePlain = unsafeBitCast(method_getImplementation(writes), to: Write.self)
    let writeAndCover: @convention(block) (NSTextView) -> Void = { input in
      writePlain(input, write)
      // On the main thread, as every question of a reader: none comes between.
      cover(input)
    }
    method_setImplementation(writes, imp_implementationWithBlock(writeAndCover))

    let takeNext = unsafeBitCast(method_getImplementation(takes), to: Take.self)
    let letGoAndTake: @convention(block) (NSTextView, NSTextField?) -> Void = { input, next in
      if let last = secret, last !== next {
        last.stringValue = dots(last.stringValue)
        last.cell?.setAccessibilitySubrole(.secureTextField)
        secret = nil
      }
      takeNext(input, take, next)
      if let next { mark(next) }
    }
    method_setImplementation(takes, imp_implementationWithBlock(letGoAndTake))

    let answer = unsafeBitCast(method_getImplementation(calls), to: Call.self)
    let listen: @convention(block) (NSTextView, FlutterMethodCall, AnyObject) -> Void = {
      input, said, result in
      switch said.method {
      case "TextInput.setClient":
        read((said.arguments as? [Any])?.last)
        name(input)
        answer(input, call, said, result)
      case "TextInput.updateConfig":
        // The field's eye. The engine doesn't know this call.
        read(said.arguments)
        name(input)
        answer(input, call, said, result)
        if input.superview != nil { writeAndCover(input) }
      case "TextInput.clearClient":
        answer(input, call, said, result)
        input.perform(take, with: nil)
        read(nil)
        name(input)
      default:
        answer(input, call, said, result)
      }
    }
    method_setImplementation(calls, imp_implementationWithBlock(listen))
  }

  /// Takes from a field's configuration whether it hides its text, and whether it
  /// can: such a field leaves quotes as they are typed, also while its eye shows the
  /// text, and no other does (`NfTextField`).
  private static func read(_ configuration: Any?) {
    let field = configuration as? [String: Any]
    hidden = field?["obscureText"] as? Bool ?? false
    canHide = hidden || field?["smartQuotesType"] as? String == "0"
  }

  /// Has the input itself say whether it is a password's, for a field that is
  /// still empty.
  private static func name(_ input: NSTextView) {
    input.setAccessibilityRole(hidden ? .textField : .textArea)
    input.setAccessibilitySubrole(hidden ? .secureTextField : nil)
  }

  /// Has the native field that is typed in say whether it is a password's.
  private static func mark(_ field: NSTextField) {
    field.cell?.setAccessibilitySubrole(hidden ? .secureTextField : nil)
    if canHide { secret = field }
  }

  /// Puts a dot for each letter of a hidden text, as the field on the screen does.
  private static func cover(_ input: NSTextView) {
    let field = input.value(forKey: "client") as? NSTextField
    if let field { mark(field) }
    guard hidden else { return }
    let selection = input.selectedRange()
    if let field {
      field.stringValue = dots(field.stringValue)
    } else {
      input.string = dots(input.string)
    }
    input.setSelectedRange(selection)
  }

  private static func dots(_ text: String) -> String {
    String(repeating: "\u{2022}", count: text.utf16.count)
  }
}

/// Tells what macOS knows of the person's needs: at once, and at each change.
private final class Accessibility: NSObject, FlutterStreamHandler {
  private let early: EarlyReader
  private var voiceOver: NSKeyValueObservation?
  private var display: NSObjectProtocol?

  init(_ early: EarlyReader) { self.early = early }

  func onListen(withArguments arguments: Any?, eventSink tell: @escaping FlutterEventSink)
    -> FlutterError?
  {
    stop()
    // Whoever listens runs.
    early.tellAgain()
    let say = {
      let workspace = NSWorkspace.shared
      tell([
        "reader": workspace.isVoiceOverEnabled,
        "lessMotion": workspace.accessibilityDisplayShouldReduceMotion,
      ])
    }
    // Neither promises the main thread, which the channel needs.
    voiceOver = NSWorkspace.shared.observe(\.isVoiceOverEnabled) { _, _ in
      DispatchQueue.main.async(execute: say)
    }
    display = NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
      object: nil,
      queue: .main
    ) { _ in say() }
    say()
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    stop()
    return nil
  }

  private func stop() {
    voiceOver?.invalidate()
    voiceOver = nil
    if let display { NSWorkspace.shared.notificationCenter.removeObserver(display) }
    display = nil
  }
}

/// VoiceOver tells an app that it reads as soon as the app is there. One that
/// starts hidden runs no engine by then: Flutter's takes the word, but can't pass
/// it on, and shows an empty window until VoiceOver is off and on again. So it is
/// told once more when it runs.
private final class EarlyReader {
  private static let word = Notification.Name(
    "NSApplicationDidChangeAccessibilityEnhancedUserInterfaceNotification")
  private static let key = "AXEnhancedUserInterface"

  private var isOn = false
  private var hearing: NSObjectProtocol?

  init() {
    hearing = NotificationCenter.default.addObserver(
      forName: Self.word, object: nil, queue: nil
    ) { [weak self] in self?.isOn = $0.userInfo?[Self.key] as? Bool ?? false }
  }

  func tellAgain() {
    guard let hearing else { return }
    NotificationCenter.default.removeObserver(hearing)
    self.hearing = nil
    guard isOn else { return }
    // It listens to changes only.
    for isOn in [false, true] {
      NotificationCenter.default.post(
        name: Self.word, object: NSApp, userInfo: [Self.key: isOn])
    }
  }
}
