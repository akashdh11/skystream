#if os(macOS)
  import CoreGraphics
  import CoreVideo
  import XCTest

  /// The shell's own file, which stands here as a link.
  final class HdrStillTests: XCTestCase {
    private func picture(_ format: OSType, curve: CFString?, matrix: CFString?) throws -> CVPixelBuffer {
      var made: CVPixelBuffer?
      CVPixelBufferCreate(nil, 4, 2, format, nil, &made)
      let picture = try XCTUnwrap(made)
      for (key, value) in [(kCVImageBufferTransferFunctionKey, curve), (kCVImageBufferYCbCrMatrixKey, matrix)] {
        if let value { CVBufferSetAttachment(picture, key, value, .shouldPropagate) }
      }
      return picture
    }

    private func fill(_ picture: CVPixelBuffer, plane: Int, _ values: [UInt16]) throws {
      CVPixelBufferLockBaseAddress(picture, [])
      defer { CVPixelBufferUnlockBaseAddress(picture, []) }
      let isFlat = CVPixelBufferGetPlaneCount(picture) == 0
      let first = try XCTUnwrap(
        isFlat ? CVPixelBufferGetBaseAddress(picture) : CVPixelBufferGetBaseAddressOfPlane(picture, plane))
      let row = isFlat ? CVPixelBufferGetBytesPerRow(picture) : CVPixelBufferGetBytesPerRowOfPlane(picture, plane)
      for y in 0..<2 {
        let line = (first + y * row).assumingMemoryBound(to: UInt16.self)
        for x in 0..<4 { for (i, value) in values.enumerated() { line[x * values.count + i] = value } }
      }
    }

    /// Red, green and blue of its first point, 1 for the most.
    private func colour(_ image: CGImage) throws -> [Double] {
      let data = try XCTUnwrap(image.dataProvider?.data as Data?)
      return data.withUnsafeBytes { bytes in
        (0..<3).map { Double(bytes.load(fromByteOffset: $0 * 2, as: UInt16.self)) / 65535 }
      }
    }

    /// The numbers of one film that there is both ways: Dolby's own at three of its points, and what stands there in
    /// its version with an HDR10 picture.
    func testDolbysNumbersBecomeTheColoursOfTheSameFilmInHdr10() throws {
      for (dolby, hdr10) in [
        ([488, 601, 382], [0.489, 0.400, 0.570]), ([488, 567, 372], [0.472, 0.408, 0.575]),
        ([488, 561, 369], [0.468, 0.410, 0.575]),
      ] as [([UInt16], [Double])] {
        let film = try picture(
          kCVPixelFormatType_444YpCbCr10BiPlanarFullRange, curve: kCVImageBufferTransferFunction_SMPTE_ST_2084_PQ,
          matrix: nil)
        try fill(film, plane: 0, [dolby[0] << 6])
        try fill(film, plane: 1, [dolby[1] << 6, dolby[2] << 6])
        XCTAssertEqual(HdrStill.colours(of: film), .dolby)
        let image = try XCTUnwrap(HdrStill.image(of: film, .dolby))
        XCTAssertEqual(image.colorSpace?.name, CGColorSpace.itur_2100_PQ)
        for (seen, wanted) in zip(try colour(image), hdr10) { XCTAssertEqual(seen, wanted, accuracy: 0.01) }
      }
    }

    func testWhatIsBrighterThanWhiteStaysSo() throws {
      for (curve, name) in [
        (kCVImageBufferTransferFunction_SMPTE_ST_2084_PQ, CGColorSpace.itur_2100_PQ),
        (kCVImageBufferTransferFunction_ITU_R_2100_HLG, CGColorSpace.itur_2100_HLG),
      ] {
        let film = try picture(kCVPixelFormatType_64RGBALE, curve: curve, matrix: kCVImageBufferYCbCrMatrix_ITU_R_2020)
        try fill(film, plane: 0, [58_000, 40_000, 20_000, .max])
        XCTAssertEqual(HdrStill.colours(of: film), .named(name))
        let image = try XCTUnwrap(HdrStill.image(of: film, .named(name)))
        XCTAssertEqual(image.colorSpace?.name, name)
        let wanted = [58_000, 40_000, 20_000].map { Double($0) / 65535 }
        for (seen, wanted) in zip(try colour(image), wanted) { XCTAssertEqual(seen, wanted, accuracy: 0.002) }
      }
    }

    func testAnyOtherFilmIsLeftToTheSystem() throws {
      let film = try picture(
        kCVPixelFormatType_64RGBALE, curve: kCVImageBufferTransferFunction_ITU_R_709_2,
        matrix: kCVImageBufferYCbCrMatrix_ITU_R_709_2)
      XCTAssertNil(HdrStill.colours(of: film))
      XCTAssertNil(HdrStill.colours(of: try picture(kCVPixelFormatType_32BGRA, curve: nil, matrix: nil)))
    }
  }
#endif
