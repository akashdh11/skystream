import Foundation

/// Subtitle files in UTF-8, whatever they are written in.
///
/// No file says its encoding. The viewer can set one, but that holds for every file, so what the bytes leave no doubt
/// about goes first: a byte order mark, UTF-16, UTF-8.
public enum SubtitleCharset {
  /// The file in UTF-8, without a byte order mark. Nil if it is no text or can't be read.
  ///
  /// `charset` is an IANA name such as `windows-1251`, or an alias of one such as `CP1251`. Where it is nil, unknown or
  /// can't be true, the letters tell the encoding. They need a few lines of text for that, and some 10 ms: too long for
  /// the main thread.
  public static func utf8(_ data: Data, charset: String?) -> Data? {
    if data.starts(with: [0xEF, 0xBB, 0xBF]) { return fromUtf8(data.dropFirst(3)) }
    if data.starts(with: [0xFF, 0xFE]) { return fromUtf16(data.dropFirst(2), isBigEndian: false) }
    if data.starts(with: [0xFE, 0xFF]) { return fromUtf16(data.dropFirst(2), isBigEndian: true) }

    let head = data.prefix(4096)
    if let isBigEndian = utf16Order(head) { return fromUtf16(data, isBigEndian: isBigEndian) }
    let sample = foreignLines(of: data)
    if isReadable(String(decoding: sample, as: UTF8.self)) { return fromUtf8(data) }
    guard !isBinary(head) else { return nil }
    guard !sample.isEmpty else { return fromUtf8(data) }
    if let charset, let named = decoded(data, as: charset, sample) { return named }
    return decoded(data, as: likelyCharset(of: data, sample), sample)
  }

  /// The first lines with letters beyond ASCII, some 8 KB of them. They tell the encoding as well as the whole file
  /// does, which can have megabytes of effects.
  private static func foreignLines(of data: Data) -> Data {
    let size = 8 * 1024
    let isLineEnd: (UInt8) -> Bool = { $0 == 0x0A || $0 == 0x0D }
    var lines = Data()
    var rest = data
    while lines.count < size, let letter = rest.firstIndex(where: { $0 > 0x7F }) {
      // Effects can put kilobytes of numbers before the words of a line.
      let start = max(rest[..<letter].lastIndex(where: isLineEnd) ?? rest.startIndex, letter - 100)
      let end = rest[letter...].firstIndex(where: isLineEnd) ?? rest.endIndex
      lines += rest[start..<end].prefix(size)
      rest = rest[end...]
    }
    return lines
  }

  // What shows by itself.

  /// Without a mark, UTF-16 shows in the digits, blanks and line ends: every second byte of them is zero.
  private static func utf16Order(_ head: Data) -> Bool? {
    var even = 0
    var odd = 0
    for (index, byte) in head.enumerated() where byte == 0 {
      if index.isMultiple(of: 2) { even += 1 } else { odd += 1 }
    }
    guard max(even, odd) * 16 > head.count else { return nil }
    return even > 4 * odd ? true : odd > 4 * even ? false : nil
  }

  private static func fromUtf8(_ data: Data) -> Data {
    Data(String(decoding: data, as: UTF8.self).utf8)
  }

  private static func fromUtf16(_ data: Data, isBigEndian: Bool) -> Data {
    let bytes = [UInt8](data)
    let units = stride(from: 0, to: bytes.count - 1, by: 2).map { index in
      let first = UInt16(bytes[index])
      let second = UInt16(bytes[index + 1])
      return isBigEndian ? first << 8 | second : second << 8 | first
    }
    return Data(String(decoding: units, as: UTF16.self).utf8)
  }

  /// Whether there are letters beyond ASCII, and most of them could be read. In the wrong encoding that isn't so, while
  /// a broken one here and there says nothing.
  private static func isReadable(_ text: String) -> Bool {
    var letters = 0
    var broken = 0
    for scalar in text.unicodeScalars where scalar.value > 0x7F {
      letters += 1
      if scalar == "\u{FFFD}" { broken += 1 }
    }
    return letters > 0 && broken * 4 <= letters
  }

  /// Text has next to no control characters, but for blanks and line ends.
  private static func isBinary(_ head: Data) -> Bool {
    head.count { $0 < 0x20 && !(0x09...0x0D).contains($0) } * 50 > head.count
  }

  // The encodings that need a name.

  /// Files go by the narrow name of an encoding and use the letters of the wide one, which has all the others too.
  private static let wider = [
    "us-ascii": "windows-1252", "iso-8859-1": "windows-1252", "iso-8859-8": "windows-1255",
    "iso-8859-9": "windows-1254", "iso-8859-11": "windows-874", "gb2312": "gb18030", "gbk": "gb18030",
    "cp936": "gb18030", "big5": "big5-hkscs", "cp950": "big5-hkscs", "shift_jis": "cp932", "euc-kr": "cp949",
  ]

  /// Nil for a name that Foundation doesn't know, and for the Unicode ones: those showed by themselves, or aren't true.
  private static func encoding(_ charset: String) -> String.Encoding? {
    let known = CFStringConvertIANACharSetNameToEncoding(charset as CFString)
    guard known != kCFStringEncodingInvalidId,
      let name = (CFStringConvertEncodingToIANACharSetName(known) as String?)?.lowercased(), !name.hasPrefix("utf-")
    else { return nil }
    let wide = wider[name].map { CFStringConvertIANACharSetNameToEncoding($0 as CFString) } ?? known
    return String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(wide))
  }

  /// Nil for a name that isn't known, or can't be true.
  private static func decoded(_ data: Data, as charset: String, _ sample: Data) -> Data? {
    guard let encoding = encoding(charset), isReadable(text(sample, in: encoding)) else { return nil }
    return Data(text(data, in: encoding).utf8)
  }

  /// The text, with a sign in the place of each letter that can't be read.
  private static func text(_ data: Data, in encoding: String.Encoding) -> String {
    // Foundation gives up at the first byte that is wrong. That should cost a letter, not the whole file.
    if let text = String(data: data, encoding: encoding) { return text }
    var text: NSString?
    NSString.stringEncoding(
      for: data,
      encodingOptions: [
        .suggestedEncodingsKey: [encoding.rawValue], .useOnlySuggestedEncodingsKey: true, .allowLossyKey: true,
        .lossySubstitutionKey: "\u{FFFD}",
      ], convertedString: &text, usedLossyConversion: nil)
    return text as String? ?? "\u{FFFD}"
  }

  // What files without a name are in. Foundation knows many more, and takes short files for those.
  private static let windows = [
    "windows-1250", "windows-1251", "windows-1252", "windows-1253", "windows-1254", "windows-1255", "windows-1256",
    "windows-1257", "windows-874",
  ]
  private static let iso = ["iso-8859-2", "iso-8859-5", "iso-8859-6", "iso-8859-7", "iso-8859-15"]
  private static let asian = ["gb18030", "big5-hkscs", "cp932", "euc-jp", "cp949"]

  /// ‚ „ … ‘ ’ “ ” • – — in every Windows encoding.
  private static let signs: Set<UInt8> = [0x82, 0x84, 0x85, 0x91, 0x92, 0x93, 0x94, 0x95, 0x96, 0x97]

  /// The encoding in which the letters make the most sense.
  private static func likelyCharset(of data: Data, _ sample: Data) -> String {
    let (plain, foreign) = lettersOfWords(in: data)
    // English with a "café" here and there, or with nothing but signs: Foundation takes a "£" for half a Japanese letter
    // and a "¶" for a Polish one, however many there are. Slovenian has the fewest foreign letters of those that need
    // the right encoding, some 3 in 100.
    guard foreign * 150 > plain + foreign else { return "windows-1252" }

    // It takes Spanish with a "–" for Polish, and Thai with a "…" for French. So it is asked again without the signs,
    // except where they are halves of letters. The ISO encodings don't have them.
    var likely = guess(sample, among: windows + iso + asian)
    if !asian.contains(likely), sample.contains(where: signs.contains) {
      likely = guess(Data(sample.map { signs.contains($0) ? 0x20 : $0 }), among: windows)
    }

    // It often takes Hebrew for Cyrillic. No page of that is without a "я" or a "ј", and Hebrew has nothing in their
    // places.
    let onlyCyrillic: [UInt8] = [0xDF, 0xFF, 0xA3, 0xBC]
    if likely == "windows-1251", data.count(where: onlyCyrillic.contains) * 300 < foreign { return "windows-1255" }
    return likely
  }

  /// The letters of what is said. Markup has plain ones alone, and in a file full of effects there are more of them than
  /// of words. So it doesn't count: `<i>`, `{\an8}`, `\N`, and of an ASS file all but the last field of its events.
  private static func lettersOfWords(in data: Data) -> (plain: Int, foreign: Int) {
    var said = (plain: 0, foreign: 0)
    var inEvents = said
    var hasEvents = false
    for line in data.split(whereSeparator: { $0 == 0x0A || $0 == 0x0D }) {
      var words = line
      let isEvent = line.starts(with: Array("Dialogue:".utf8))
      if isEvent {
        hasEvents = true
        for _ in 0..<9 {
          words = words.drop { $0 != UInt8(ascii: ",") }.dropFirst()
        }
      } else if hasEvents {
        continue
      }
      let (plain, foreign) = letters(in: words)
      if isEvent {
        inEvents = (inEvents.plain + plain, inEvents.foreign + foreign)
      } else {
        said = (said.plain + plain, said.foreign + foreign)
      }
    }
    return hasEvents ? inEvents : said
  }

  private static func letters(in line: Data) -> (plain: Int, foreign: Int) {
    var plain = 0
    var foreign = 0
    var endOfTag: UInt8?
    var isEscaped = false
    for byte in line {
      if let end = endOfTag {
        if byte == end { endOfTag = nil }
        continue
      }
      defer { isEscaped = byte == UInt8(ascii: "\\") }
      switch byte {
      case UInt8(ascii: "<"): endOfTag = UInt8(ascii: ">")
      case UInt8(ascii: "{"): endOfTag = UInt8(ascii: "}")
      case UInt8(ascii: "A")...UInt8(ascii: "Z"), UInt8(ascii: "a")...UInt8(ascii: "z"): if !isEscaped { plain += 1 }
      // Where all Windows encodings have letters. In between are the signs of the western ones, £ and ¶ among them.
      case 0x8A, 0x8C, 0x8E, 0x9A, 0x9C, 0x9E, 0x9F, 0xC0...: foreign += 1
      default: break
      }
    }
    return (plain, foreign)
  }

  /// Foundation knows how often each letter occurs in a language.
  private static func guess(_ sample: Data, among names: [String]) -> String {
    let answer = NSString.stringEncoding(
      for: sample,
      encodingOptions: [
        .suggestedEncodingsKey: names.compactMap { encoding($0)?.rawValue }, .useOnlySuggestedEncodingsKey: true,
        .allowLossyKey: false,
      ], convertedString: nil, usedLossyConversion: nil)
    return names.first { encoding($0)?.rawValue == answer } ?? "windows-1252"
  }
}
