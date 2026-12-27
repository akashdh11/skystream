// A window with AVPlayer in it and nothing else, for heat.sh to compare with: what the system itself takes for a film.
//   plain URL
import AVFoundation
import AppKit

final class Picture: NSView {
  init(_ player: AVPlayer) {
    super.init(frame: .zero)
    let layer = AVPlayerLayer(player: player)
    layer.videoGravity = .resizeAspect
    layer.backgroundColor = NSColor.black.cgColor
    self.layer = layer
    wantsLayer = true
  }

  required init?(coder: NSCoder) { nil }
}

final class Window: NSWindow {
  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }
}

setvbuf(stdout, nil, _IOLBF, 0)
guard CommandLine.arguments.count == 2, let url = URL(string: CommandLine.arguments[1]) else {
  print("usage: plain URL")
  exit(2)
}
let app = NSApplication.shared
// As the example's window (MainFlutterWindow.swift): in a corner, above the others, never with the keyboard.
app.setActivationPolicy(.accessory)
let player = AVPlayer(url: url)
player.volume = 0
let window = Window(
  contentRect: NSRect(x: 0, y: 0, width: 800, height: 600),
  styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
window.level = .floating
window.ignoresMouseEvents = true
window.contentView = Picture(player)
if let screen = NSScreen.screens.first?.visibleFrame {
  window.setFrameOrigin(NSPoint(x: screen.maxX - window.frame.width, y: screen.minY))
}
window.orderFrontRegardless()
player.play()
let report = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { _ in
  let plays = player.timeControlStatus == .playing
  let place = player.currentTime().seconds
  let isSeen = window.occlusionState.contains(.visible)
  print(
    "HEAT {\"state\":\"ready\",\"plays\":\(plays),\"place\":\(place.isFinite ? Int(place) : 0),"
      + "\"route\":\"AVPlayer\",\"seen\":\(isSeen)}")
}
app.run()
