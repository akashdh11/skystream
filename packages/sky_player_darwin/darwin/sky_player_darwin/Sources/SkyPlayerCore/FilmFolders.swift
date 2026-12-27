import Foundation

/// What the films keep on this device while they play: AetherEngine's picture and sound, and the subtitle files beside
/// a film.
///
/// Each film has a folder of its own in one of `homes`, and whoever plays it holds a lock on one file in there. The
/// system lets go of the lock when the app ends. So a folder that nobody holds was left by an app that was ended in the
/// middle of a film, with up to some gigabytes in it. AetherEngine clears those away by itself, but only at a next film,
/// and an hour after they were made.
public struct FilmFolders: Sendable {
  /// AetherEngine's own name for that file.
  static let marker = "session.lock"

  private let homes: [URL]

  public init(in homes: [URL]) { self.homes = homes }

  /// How many bytes they hold together, those of the film that plays too.
  public func bytes() -> Int {
    homes.reduce(0) { sum, home in
      // A film may end meanwhile, so a file that isn't there any more is none.
      let files = FileManager.default.enumerator(
        at: home, includingPropertiesForKeys: [.fileSizeKey], errorHandler: { _, _ in true })
      return (files?.lazy.compactMap { $0 as? URL } ?? []).reduce(sum) { sum, file in
        sum + ((try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
      }
    }
  }

  /// Removes all but those of the film that plays. What can't be removed keeps none of the others: the first such error
  /// is thrown at the end.
  public func clear() throws {
    var failure: Error?
    for folder in homes.flatMap(Self.folders) {
      do { try Self.remove(folder) } catch { failure = failure ?? error }
    }
    if let failure { throw failure }
  }

  /// Says that `folder` is in use, for as long as the answer lives.
  static func hold(_ folder: URL) -> FileHandle? {
    let file = open(folder.appending(path: marker).path(percentEncoded: false), O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
    guard file >= 0 else { return nil }
    let handle = FileHandle(fileDescriptor: file, closeOnDealloc: true)
    return flock(file, LOCK_EX | LOCK_NB) == 0 ? handle : nil
  }

  private static func folders(in home: URL) -> [URL] {
    let all = try? FileManager.default.contentsOfDirectory(at: home, includingPropertiesForKeys: [.isDirectoryKey])
    // A link to a folder is none.
    return (all ?? []).filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true }
  }

  private static func remove(_ folder: URL) throws {
    do {
      // One with nothing else in it may just be being made. Even a glance at its lock could keep that from its film.
      let files = try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))
      guard files.contains(marker), files.count > 1 else { return }
      let file = open(folder.appending(path: marker).path(percentEncoded: false), O_RDWR | O_NOFOLLOW | O_CLOEXEC)
      guard file >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
      defer { close(file) }
      if flock(file, LOCK_EX | LOCK_NB) == 0 { try FileManager.default.removeItem(at: folder) }
    } catch CocoaError.fileNoSuchFile, CocoaError.fileReadNoSuchFile, POSIXError.ENOENT {
      // Its film has ended meanwhile.
    }
  }
}
