import CoreGraphics
import CoreVideo
import VideoToolbox

/// A picture that is brighter than white, as an image that keeps this. The system's own way (`VTCreateCGImageFrom…`)
/// cuts it off there.
enum HdrStill {
  /// How the numbers of a picture stand for light.
  enum Colours: Equatable {
    /// By the name that Core Graphics has for them.
    case named(CFString)
    /// Dolby Vision without a picture for other screens in it (profile 5): intensity, and two differences on Dolby's own
    /// axes, where every other film has brightness, blue and red. The system says no more of it than its curve, and
    /// would make it green and violet.
    ///
    /// The film also carries a small correction for each scene, which only the player's layer works in. Without it the
    /// picture is a little off, and that will do for some seconds.
    case dolby
  }

  /// Nil: nothing in it is brighter than white.
  static func colours(of picture: CVPixelBuffer) -> Colours? {
    func says(_ key: CFString) -> CFString? { CVBufferCopyAttachment(picture, key, nil).map { $0 as! CFString } }
    switch says(kCVImageBufferTransferFunctionKey) {
    case kCVImageBufferTransferFunction_ITU_R_2100_HLG: return .named(CGColorSpace.itur_2100_HLG)
    case kCVImageBufferTransferFunction_SMPTE_ST_2084_PQ:
      return says(kCVImageBufferYCbCrMatrixKey) == nil ? .dolby : .named(CGColorSpace.itur_2100_PQ)
    default: return nil
    }
  }

  /// Smaller than a 4K picture: it takes eight bytes a point, and lies there for some seconds only. In Dolby's numbers
  /// each point is reckoned here, while the main thread waits.
  static func image(of picture: CVPixelBuffer, _ colours: Colours) -> CGImage? {
    let most = colours == .dolby ? 720 : 1440
    var (width, height) = (CVPixelBufferGetWidth(picture), CVPixelBufferGetHeight(picture))
    if height > most { (width, height) = (width * most / height, most) }
    switch colours {
    case .named(let name):
      guard let flat = copy(of: picture, width, height, kCVPixelFormatType_64RGBALE) else { return nil }
      CVPixelBufferLockBaseAddress(flat, .readOnly)
      defer { CVPixelBufferUnlockBaseAddress(flat, .readOnly) }
      let row = CVPixelBufferGetBytesPerRow(flat)
      return CVPixelBufferGetBaseAddress(flat).flatMap {
        image(Data(bytes: $0, count: row * height), width, height, row: row, name)
      }
    case .dolby:
      guard let flat = copy(of: picture, width, height, kCVPixelFormatType_444YpCbCr10BiPlanarFullRange) else {
        return nil
      }
      return points(of: flat, width, height).flatMap {
        image($0, width, height, row: width * 8, CGColorSpace.itur_2100_PQ)
      }
    }
  }

  private static func image(_ points: Data, _ width: Int, _ height: Int, row: Int, _ name: CFString) -> CGImage? {
    guard let space = CGColorSpace(name: name), let data = CGDataProvider(data: points as CFData) else { return nil }
    return CGImage(
      width: width, height: height, bitsPerComponent: 16, bitsPerPixel: 64, bytesPerRow: row, space: space,
      bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue).union(.byteOrder16Little),
      provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
  }

  /// Red, green and blue for each point of a picture in Dolby's numbers.
  private static func points(of flat: CVPixelBuffer, _ width: Int, _ height: Int) -> Data? {
    CVPixelBufferLockBaseAddress(flat, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(flat, .readOnly) }
    guard let first = CVPixelBufferGetBaseAddressOfPlane(flat, 0),
      let second = CVPixelBufferGetBaseAddressOfPlane(flat, 1)
    else { return nil }
    let rows = (CVPixelBufferGetBytesPerRowOfPlane(flat, 0), CVPixelBufferGetBytesPerRowOfPlane(flat, 1))
    var points = Data(count: width * height * 8)
    points.withUnsafeMutableBytes { bytes in
      let points = bytes.bindMemory(to: UInt16.self)
      for y in 0..<height {
        let bright = (first + y * rows.0).assumingMemoryBound(to: UInt16.self)
        let colour = (second + y * rows.1).assumingMemoryBound(to: UInt16.self)
        for x in 0..<width {
          let rgb = curved(rgb(level(bright[x]), level(colour[2 * x]) - 0.5, level(colour[2 * x + 1]) - 0.5))
          let at = (y * width + x) * 4
          for i in 0..<3 { points[at + i] = UInt16(rgb[i] * 65535) }
        }
      }
    }
    return points
  }

  /// Ten bits, at the top of sixteen.
  private static func level(_ value: UInt16) -> Float { Float(value >> 6) / 1023 }

  /// Light by BT.2020's primaries, 1 for 10,000 nits.
  private static func rgb(_ i: Float, _ p: Float, _ t: Float) -> SIMD3<Float> {
    let cones = light(
      SIMD3(i + 0.0975689 * p + 0.205226 * t, i - 0.1138765 * p + 0.133217 * t, i + 0.0326151 * p - 0.6768871 * t))
    // Each cone also got a fiftieth of what the other two did.
    let own = cones * 1.0638978 - (cones.x + cones.y + cones.z) * 0.0212993
    return SIMD3(
      3.06441879 * own.x - 2.16597676 * own.y + 0.10155818 * own.z,
      -0.65612108 * own.x + 1.78554118 * own.y - 0.12943749 * own.z,
      0.01736321 * own.x - 0.04725154 * own.y + 1.03004253 * own.z)
  }

  // SMPTE ST 2084, both ways, from tables: the powers would take a second.
  private static let size = 4096
  private static let toLight: [Float] = (0...size).map { step in
    let e = powf(Float(step) / Float(size), 1 / 78.84375)
    return powf(max(e - 0.8359375, 0) / (18.8515625 - 18.6875 * e), 1 / 0.1593017578125)
  }
  /// By the fourth root, or the dark would have too few steps.
  private static let toCurve: [Float] = (0...size).map { step in
    let root = Float(step) / Float(size)
    let y = powf(root * root * root * root, 0.1593017578125)
    return powf((0.8359375 + 18.8515625 * y) / (1 + 18.6875 * y), 78.84375)
  }

  private static func look(_ value: Float, in table: [Float]) -> Float {
    let at = min(max(value, 0), 1) * Float(size)
    let low = min(Int(at), size - 1)
    return table[low] + (table[low + 1] - table[low]) * (at - Float(low))
  }
  private static func light(_ v: SIMD3<Float>) -> SIMD3<Float> {
    SIMD3(look(v.x, in: toLight), look(v.y, in: toLight), look(v.z, in: toLight))
  }
  private static func curved(_ v: SIMD3<Float>) -> SIMD3<Float> {
    let root = pointwiseMax(v, SIMD3(repeating: 0)).squareRoot().squareRoot()
    return SIMD3(look(root.x, in: toCurve), look(root.y, in: toCurve), look(root.z, in: toCurve))
  }

  /// Laid out so that it can be read, and no larger than needed. The numbers go on standing for the same light.
  private static func copy(of picture: CVPixelBuffer, _ width: Int, _ height: Int, _ format: OSType) -> CVPixelBuffer? {
    var flat: CVPixelBuffer?
    var session: VTPixelTransferSession?
    CVPixelBufferCreate(nil, width, height, format, nil, &flat)
    VTPixelTransferSessionCreate(allocator: nil, pixelTransferSessionOut: &session)
    guard let flat, let session else { return nil }
    defer { VTPixelTransferSessionInvalidate(session) }
    return VTPixelTransferSessionTransferImage(session, from: picture, to: flat) == noErr ? flat : nil
  }
}
