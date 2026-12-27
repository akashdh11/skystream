// Makes the app's icons for macOS, Windows and Linux from one picture, on a Mac:
//
//   swift tool/app_icons.swift [REPOSITORY]
//
// The picture is the App Store icon of the iPhone, a full square: iPhones and
// iPads cut it to their shape by themselves, and Android has layers of its own.
// Nobody does that on Windows, on Linux and on a Mac before macOS 26, so these
// icons bring their shape along: the one that macOS gives every icon.
import AppKit
import SwiftUI

let root = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? ".")
let set = "Runner/Assets.xcassets/AppIcon.appiconset"
let source = root.appending(path: "ios/\(set)/AppIcon~ios-marketing.png")

func stop(_ why: String) -> Never {
  FileHandle.standardError.write(Data("app_icons: \(why)\n".utf8))
  exit(1)
}

guard let art = NSImage(contentsOf: source)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
  stop("no picture at \(source.path). Run it in the repository, or name its folder.")
}
guard art.width == 1024, art.height == 1024 else {
  stop("\(source.path) has \(art.width) x \(art.height) pixels, not 1024 x 1024.")
}

/// The picture on a canvas of `size` pixels, cut to macOS's shape, `margin`
/// pixels away from each side.
func icon(_ size: Int, margin: CGFloat) -> Data {
  // The picture names no colour space, and a browser or Windows takes it for
  // sRGB. Drawn in its own, its colours stay what they are.
  let canvas = CGContext(
    data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
    space: art.colorSpace!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  canvas.interpolationQuality = .high
  let place = CGRect(x: 0, y: 0, width: size, height: size).insetBy(dx: margin, dy: margin)
  // Measured on macOS 27's own icons: a radius of 214 on a side of 824.
  let shape = RoundedRectangle(cornerRadius: place.width * 214 / 824, style: .continuous)
  canvas.addPath(shape.path(in: place).cgPath)
  canvas.clip()
  canvas.draw(art, in: place)
  return NSBitmapImageRep(cgImage: canvas.makeImage()!).representation(using: .png, properties: [:])!
}

/// macOS keeps 100 of 1024 free on each side, for the shadow that it draws.
func macIcon(_ size: Int) -> Data { icon(size, margin: CGFloat(size) * 100 / 1024) }

/// Windows and Linux draw no shadow, and their icons fill their place: 1 of 32
/// stays free from 48 pixels on. In whole pixels, so that the sides are sharp.
func plainIcon(_ size: Int) -> Data { icon(size, margin: size < 48 ? 0 : CGFloat(size / 32)) }

func write(_ data: Data, _ path: String) throws {
  let file = root.appending(path: path)
  try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
  try data.write(to: file)
}

for size in [16, 32, 64, 128, 256, 512, 1024] { try write(macIcon(size), "macos/\(set)/app_icon_\(size).png") }

// The .deb and the AppImage take theirs from here.
for size in [32, 48, 64, 128, 256, 512] { try write(plainIcon(size), "linux/packaging/icons/\(size).png") }

// What the title bar and the taskbar ask for at 100, 125, 150 and 200 %, and
// what Explorer shows.
let sizes = [16, 20, 24, 32, 40, 48, 64, 128, 256]
let pictures = sizes.map(plainIcon)
var ico = Data()
func add<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { ico.append(contentsOf: $0) } }
[0, 1, UInt16(sizes.count)].forEach(add)
var start = UInt32(6 + 16 * sizes.count)
for (size, picture) in zip(sizes, pictures) {
  // Width and height, where 0 stands for 256; no palette; one plane of 32 bits.
  [UInt8(truncatingIfNeeded: size), UInt8(truncatingIfNeeded: size), 0, 0].forEach(add)
  [UInt16(1), 32].forEach(add)
  [UInt32(picture.count), start].forEach(add)
  start += UInt32(picture.count)
}
pictures.forEach { ico.append($0) }
try write(ico, "windows/runner/resources/app_icon.ico")
