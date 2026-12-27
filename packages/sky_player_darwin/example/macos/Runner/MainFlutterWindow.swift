import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  /// tool/acceptance/heat.sh measures it while nobody is there, and whoever comes back finds the keyboard where it was.
  private let isMeasured = ProcessInfo.processInfo.environment["HEAT_URL"] != nil

  override var canBecomeKey: Bool { !isMeasured }
  override var canBecomeMain: Bool { !isMeasured }

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)
    if isMeasured { standsAside() }

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }

  /// As the window of tool/acceptance/plain.swift: in a corner, above the others, and clicks go through it.
  private func standsAside() {
    NSApp.setActivationPolicy(.accessory)
    level = .floating
    ignoresMouseEvents = true
    setContentSize(NSSize(width: 800, height: 600))
    if let screen = NSScreen.screens.first?.visibleFrame {
      setFrameOrigin(NSPoint(x: screen.maxX - frame.width, y: screen.minY))
    }
  }
}
