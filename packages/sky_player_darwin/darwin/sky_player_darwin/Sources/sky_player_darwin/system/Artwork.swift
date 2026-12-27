import Foundation
import ImageIO
import MediaPlayer
import SkyPlayerCore

#if canImport(UIKit)
  import UIKit
#else
  import AppKit
#endif

/// The poster on the system's controls. Each address is asked for once in a film, and what comes too late is dropped.
@MainActor
final class Artwork {
  private(set) var picture: MPMediaItemArtwork?
  /// It has come.
  var onPicture: @MainActor () -> Void = {}
  private var url: URL?
  private var task: Task<Void, Never>?
  private var hasFailed = false

  /// `anew`: for another film, so what couldn't be had before may be there now.
  func show(_ url: URL?, anew: Bool = false) {
    guard url != self.url || anew && hasFailed else { return }
    self.url = url
    hasFailed = false
    picture = nil
    task?.cancel()
    task = url.map { url in
      Task { [weak self] in
        let small = await Self.small(url)
        guard let self, !Task.isCancelled else { return }
        guard let small else { return hasFailed = true }
        picture = Self.artwork(small)
        onPicture()
      }
    }
  }

  deinit { task?.cancel() }

  /// The controls show it no larger than this, in pixels.
  private nonisolated static let side = 600
  private nonisolated static let mostBytes = 10 << 20

  private nonisolated static func small(_ url: URL) async -> CGImage? {
    let data: Data
    if url.isFileURL {
      guard let file = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
      data = file
    } else {
      guard case .answer(let answer) = await SkyFetcher.get(url, headers: [:], seconds: 20, bytes: mostBytes),
        answer.isWhole
      else { return nil }
      data = answer.data
    }
    guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
    let options: [CFString: Any] = [
      kCGImageSourceThumbnailMaxPixelSize: side, kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceShouldCacheImmediately: true,
    ]
    return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
  }

  /// Not on the main actor: the system asks for the picture on a queue of its own.
  private nonisolated static func artwork(_ image: CGImage) -> MPMediaItemArtwork {
    let size = CGSize(width: image.width, height: image.height)
    #if canImport(UIKit)
      let picture = UIImage(cgImage: image)
    #else
      let picture = NSImage(cgImage: image, size: size)
    #endif
    return MPMediaItemArtwork(boundsSize: size) { @Sendable _ in picture }
  }
}

/// What a film is called on the system's controls. Never empty: for a film without any word the system writes a line
/// into its log that holds the film's address.
@MainActor
func nowPlayingWords(_ metadata: SkyMetadata?, _ artwork: Artwork) -> [String: Any] {
  var words: [String: Any] = [MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.video.rawValue]
  words[MPMediaItemPropertyTitle] = metadata?.title
  words[MPMediaItemPropertyArtist] = metadata?.subtitle
  words[MPMediaItemPropertyArtwork] = metadata == nil ? nil : artwork.picture
  return words
}
