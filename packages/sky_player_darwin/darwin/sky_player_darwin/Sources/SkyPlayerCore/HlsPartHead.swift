import Foundation

/// The beginning of a part of an HLS stream. AVPlayer builds no track for a picture that it can't show, and never says
/// that there is one. The part itself lists what is in it.
public enum HlsPartHead {
  public enum Picture: Sendable {
    case missing, there
    /// HEVC in a transport stream. AVPlayer wants it in MP4, and plays the sound alone: also on a TV.
    case hidden
  }

  /// Whether there is a picture in it. Nil: nobody can tell. It is under a key, say, or sound without a container.
  public static func picture(in head: Data) -> Picture? {
    inTransportStream([UInt8](head)) ?? inMp4(head).map { $0 ? .there : .missing }
  }

  // MARK: MPEG-TS

  private static let packet = 188

  private static func inTransportStream(_ bytes: [UInt8]) -> Picture? {
    // The first table names each program's own, and that one the program's streams. A checksum ends both.
    guard let programs = table(0, in: bytes) else { return nil }
    let lists = stride(from: 8, to: programs.count - 7, by: 4).compactMap { place in
      programs[place] == 0 && programs[place + 1] == 0 ? nil : table(number(at: place + 2, in: programs), in: bytes)
    }
    guard !lists.isEmpty else { return nil }
    let pictures = lists.flatMap(pictures)
    return pictures.isEmpty ? .missing : pictures.contains(.there) ? .there : .hidden
  }

  private static func pictures(_ list: [UInt8]) -> [Picture] {
    guard list.count > 12 else { return [] }
    var found: [Picture] = []
    var place = 12 + number(at: 10, in: list) % 4096
    while place + 5 <= list.count - 4 {
      let next = place + 5 + number(at: place + 3, in: list) % 4096
      let words = list[(place + 5)..<max(place + 5, min(next, list.count))]
      let isPrivate = list[place] == 6
      if hevc.contains(list[place]) || isPrivate && words.has(privateHevc) {
        found.append(.hidden)
      } else if others.contains(list[place]) || isPrivate && words.has(privateAv1) {
        found.append(.there)
      }
      place = next
    }
    return found
  }

  /// With its layers.
  private static let hevc: Set<UInt8> = [0x24, 0x25]
  /// MPEG-1 and 2, MPEG-4, H.264 with its layers and views, VVC, China's AVS, H.264 under Apple's own encryption, and
  /// VC-1.
  private static let others: Set<UInt8> = [0x01, 0x02, 0x10, 0x1B, 0x1F, 0x20, 0x33, 0x42, 0xD2, 0xD4, 0xDB, 0xEA]
  /// Sent as "private", with a word beside it that says what it is.
  private static let (privateAv1, privateHevc) = (Array("AV01".utf8), Array("HEVC".utf8))

  /// The first table in the packets of `id`. It can go over several of them.
  private static func table(_ id: Int, in bytes: [UInt8]) -> [UInt8]? {
    var table: [UInt8] = []
    for start in stride(from: 0, through: bytes.count - packet, by: packet) {
      let begins = bytes[start + 1] & 0x40 != 0
      guard bytes[start] == 0x47 else { return nil }
      guard number(at: start + 1, in: bytes) == id, begins || !table.isEmpty else { continue }
      let end = start + packet
      var place = start + 4
      // Other fields come first, and where a table begins, what is left of the one before it.
      if bytes[start + 3] & 0x20 != 0 { place += 1 + Int(bytes[place]) }
      if begins, place < end {
        table = []
        place += 1 + Int(bytes[place])
      }
      guard place < end else { continue }
      table += bytes[place..<end]
      if table.count >= 3, table.count >= 3 + number(at: 1, in: table) % 4096 {
        return Array(table.prefix(3 + number(at: 1, in: table) % 4096))
      }
    }
    return nil
  }

  /// Thirteen bits, as all of them have it. A length has twelve.
  private static func number(at place: Int, in bytes: [UInt8]) -> Int {
    Int(bytes[place] & 0x1F) << 8 | Int(bytes[place + 1])
  }

  // MARK: MP4

  /// Each track has a box `hdlr`, and eight bytes behind that name stands its kind.
  private static func inMp4(_ head: Data) -> Bool? {
    var kinds: [Data] = []
    var rest = head[...]
    while let name = rest.range(of: Data("hdlr".utf8)) {
      rest = rest[name.upperBound...]
      kinds.append(rest.dropFirst(8).prefix(4))
    }
    return kinds.isEmpty ? nil : kinds.contains(Data("vide".utf8))
  }
}

extension ArraySlice<UInt8> {
  fileprivate func has(_ word: [UInt8]) -> Bool {
    indices.contains { self[$0...].starts(with: word) }
  }
}
