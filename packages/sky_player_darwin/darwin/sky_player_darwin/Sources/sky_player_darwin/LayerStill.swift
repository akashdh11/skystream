import AVFoundation
import SkyPlayerCore
import VideoToolbox

/// The last picture of a film, read from the layer that showed it. It needs neither the film nor the layer any more.
@MainActor
final class LayerStill: PictureStill {
  let image: CGImage
  /// As the film shows it: its pixels may not be square.
  let size: CGSize
  let isHdr: Bool

  /// `size`: nil where nobody says one. Then the pixels are taken for square.
  init?(_ picture: CVPixelBuffer, size: CGSize?) {
    let pixels = CGSize(width: CVPixelBufferGetWidth(picture), height: CVPixelBufferGetHeight(picture))
    // A film that a phone took upright: the layer turns its pictures, and nobody says which way.
    if let size, (size.width < size.height) != (pixels.width < pixels.height) { return nil }
    var image: CGImage?
    let colours = HdrStill.colours(of: picture)
    if let colours {
      image = HdrStill.image(of: picture, colours)
    } else {
      VTCreateCGImageFromCVPixelBuffer(picture, options: nil, imageOut: &image)
    }
    guard let image else { return nil }
    self.image = image
    self.size = size ?? pixels
    isHdr = colours != nil
  }

  convenience init?(of layer: AVPlayerLayer) {
    guard layer.isReadyForDisplay, let picture = layer.displayedPixelBuffer() else { return nil }
    self.init(picture, size: layer.player?.currentItem?.presentationSize)
  }

  /// `format`: what the layer was given, for it hands its picture out without a word about its colours.
  convenience init?(of layer: AVSampleBufferDisplayLayer, size: CGSize?) {
    guard let picture = layer.sampleBufferRenderer.displayedPixelBuffer() else { return nil }
    self.init(picture, size: size)
  }
}
