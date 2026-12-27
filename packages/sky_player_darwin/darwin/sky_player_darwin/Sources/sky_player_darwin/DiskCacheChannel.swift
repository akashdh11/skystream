import Foundation
import SkyPlayerCore

#if os(iOS)
  import Flutter
#elseif os(macOS)
  import FlutterMacOS
#endif

/// `dev.akash.skyplayer/disk_cache`: what the app's settings ask about the films on the disk, see `SkyPlayerDarwin` in
/// Dart. It is no part of the port, since not every engine keeps some.
@MainActor
final class DiskCacheChannel {
  private let channel: FlutterMethodChannel

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "dev.akash.skyplayer/disk_cache", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      MainActor.assumeIsolated { Self.handle(call.method, result) }
    }
    Self.clearWhatWasLeft()
  }

  /// An app that is ended in the middle of a film leaves the film's part on the disk. Another one of this app that is
  /// still running keeps what it plays.
  private static func clearWhatWasLeft() { Task.detached(priority: .utility) { try? folders.clear() } }

  /// AetherEngine's two are those of its `SegmentCache` and its `SoftwarePacketDiskFIFO`. mpv keeps nothing on the disk.
  private nonisolated static let folders = {
    let temporary = FileManager.default.temporaryDirectory
    return FilmFolders(in: [
      temporary.appending(path: "aether-segments", directoryHint: .isDirectory),
      temporary.appending(path: "aether-software-packets", directoryHint: .isDirectory),
      DarwinBackends.subtitles("aether"), DarwinBackends.subtitles("mpv"),
    ])
  }()

  /// A film may have thousands of files, so nobody goes through them on the main thread.
  private static func handle(_ method: String, _ result: @escaping FlutterResult) {
    let work: @Sendable () throws -> Int?
    switch method {
    case "bytes": work = { folders.bytes() }
    case "clear":
      // It holds its folder as a film that plays does.
      LastFilm.ofThisApp.forget()
      work = {
        try folders.clear()
        return nil
      }
    case "forget":
      LastFilm.ofThisApp.forget()
      return result(nil)
    default: return result(FlutterMethodNotImplemented)
    }
    Task { @MainActor in
      do {
        result(try await Task.detached(priority: .utility, operation: work).value)
      } catch {
        // Its words hold a path.
        let error = error as NSError
        result(FlutterError(code: "disk-cache", message: "\(error.domain) \(error.code)", details: nil))
      }
    }
  }
}
