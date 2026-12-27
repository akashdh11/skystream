import XCTest

@testable import SkyPlayerCore

final class SubtitleCharsetTests: XCTestCase {
  func testAFileIsReadWithoutANameOfItsEncoding() throws {
    let table = [
      ("ru", "windows-1251"), ("ru", "iso-8859-5"), ("uk", "windows-1251"), ("bg", "windows-1251"),
      ("el", "windows-1253"), ("el", "iso-8859-7"), ("ar", "windows-1256"), ("ar", "iso-8859-6"),
      ("he", "windows-1255"), ("fr", "windows-1252"), ("fr", "iso-8859-15"), ("de", "windows-1252"),
      ("es", "windows-1252"), ("pt", "windows-1252"), ("it", "windows-1252"), ("tr", "windows-1254"),
      ("pl", "windows-1250"), ("pl", "iso-8859-2"), ("cs", "windows-1250"), ("hu", "windows-1250"),
      ("lt", "windows-1257"), ("zh", "gb18030"), ("zh-Hant", "big5"), ("ja", "shift_jis"), ("ja", "euc-jp"),
      ("ko", "euc-kr"), ("th", "windows-874"), ("sl", "windows-1250"), ("hr", "windows-1250"), ("ro", "windows-1250"),
      ("nl", "windows-1252"), ("da", "windows-1252"),
    ]
    for (language, charset) in table {
      let film = SubtitleFiles.film(language)
      XCTAssertTrue(read(try written(film, charset)) == film, "\(language) in \(charset)")
    }
  }

  /// The letters of markup are all plain ones, and there can be far more of them than of words.
  func testMarkupHidesNoLanguage() throws {
    let effects = "{\\an8\\fad(200,200)\\pos(960,1000)\\blur2\\t(0,500,\\fscx120\\fscy120)\\1c&HFFFFFF&}"
    let table = [
      ("sl", "windows-1250"), ("hr", "windows-1250"), ("cs", "windows-1250"), ("ro", "windows-1250"),
      ("tr", "windows-1254"), ("lt", "windows-1257"), ("ru", "windows-1251"), ("el", "windows-1253"),
      ("it", "windows-1252"), ("de", "windows-1252"), ("nl", "windows-1252"), ("zh", "gb18030"),
      // Files have a plain backslash. What Foundation calls "shift_jis" writes a wide one.
      ("ja", "cp932"),
    ]
    for (language, charset) in table {
      for times in [1, 5, 50] {
        let film = SubtitleFiles.film(language, times: times)
        let leaning = film.replacingOccurrences(of: ",500\r\n", with: ",500\r\n<i>")
          .replacingOccurrences(of: "\r\n\r\n", with: "</i>\r\n\r\n")
        for (form, file) in [
          ("in italics", leaning), ("as ASS", SubtitleFiles.ass(film)),
          ("with effects", SubtitleFiles.ass(film, effects: effects)),
        ] {
          XCTAssertTrue(read(try written(file, charset)) == file, "\(language) \(form), \(times) times")
        }
      }
    }
  }

  /// They have most of their letters in the same places. Some tools add a mark for the direction to every line, and
  /// some files have no capitals.
  func testHebrewAndCyrillicAreToldApart() throws {
    let marked = SubtitleFiles.film("he").replacingOccurrences(of: ".", with: ".\u{200F}")
    XCTAssertTrue(read(try written(marked, "windows-1255")) == marked)
    for language in ["ru", "uk", "bg"] {
      let small = SubtitleFiles.film(language).lowercased()
      XCTAssertTrue(read(try written(small, "windows-1251")) == small, language)
    }
  }

  /// The signs of word processors are the same in every Windows encoding, but Foundation goes by them too.
  func testDashesAndCurlySignsDontMislead() throws {
    let table = [
      ("it", "windows-1252"), ("es", "windows-1252"), ("fr", "windows-1252"), ("pt", "windows-1252"),
      ("pl", "windows-1250"), ("tr", "windows-1254"), ("lt", "windows-1257"), ("ru", "windows-1251"),
      ("el", "windows-1253"), ("he", "windows-1255"), ("ar", "windows-1256"), ("th", "windows-874"), ("zh", "gb18030"),
    ]
    for (language, charset) in table {
      for sign in ["\u{2013} ", "\u{201C}", "\u{2026}"] {
        let film = SubtitleFiles.film(language).replacingOccurrences(of: ",500\r\n", with: ",500\r\n" + sign)
        XCTAssertTrue(read(try written(film, charset)) == film, "\(language) with \(sign)")
      }
    }
  }

  func testANamedEncodingIsUsed() throws {
    let table = [
      ("ru", ["windows-1251", "Windows-1251", "cp1251", "CP1251", "koi8-r", "KOI8-R", "ibm866", "cp866"]),
      ("el", ["windows-1253", "iso-8859-7"]), ("ar", ["Windows-1256", "cp1256"]), ("he", ["windows-1255"]),
      ("fr", ["iso-8859-1", "ISO-8859-1", "latin1", "iso-8859-15", "windows-1252"]), ("tr", ["iso-8859-9", "cp1254"]),
      ("pl", ["windows-1250", "iso-8859-2"]), ("zh", ["gb2312", "GBK", "gb18030"]), ("zh-Hant", ["big5"]),
      ("ja", ["shift_jis", "Shift-JIS", "euc-jp"]), ("ko", ["euc-kr", "cp949"]), ("th", ["tis-620", "windows-874"]),
    ]
    for (language, names) in table {
      // Too short to be recognised by its letters.
      let line = try XCTUnwrap(SubtitleFiles.sentences[language]?.last)
      for name in names {
        XCTAssertEqual(read(try written(line, name), charset: name), line, "\(language) as \(name)")
      }
    }
  }

  /// The viewer's settings offer these nine.
  func testEveryWindowsEncodingIsKnown() {
    let table: [(page: Int, byte: UInt8, letter: String)] = [
      (1250, 0xB3, "ł"), (1251, 0xCF, "П"), (1252, 0xE9, "é"), (1253, 0xC1, "Α"), (1254, 0xFE, "ş"), (1255, 0xE0, "א"),
      (1256, 0xC7, "ا"), (1257, 0xE0, "ą"), (1258, 0xF0, "đ"),
    ]
    for row in table {
      XCTAssertEqual(read(Data([row.byte]), charset: "Windows-\(row.page)"), row.letter, "\(row.page)")
    }
  }

  func testAByteOrderMarkGoesBeforeAName() throws {
    let line = "Привет, Zoë! 你好"
    let table: [(mark: [UInt8], charset: String)] = [
      ([0xEF, 0xBB, 0xBF], "utf-8"), ([0xFF, 0xFE], "utf-16le"), ([0xFE, 0xFF], "utf-16be"),
    ]
    for (mark, charset) in table {
      let file = Data(mark) + (try written(line, charset))
      for name in [nil, "windows-1251", "utf-8", "utf-16le", "klingon"] {
        XCTAssertEqual(read(file, charset: name), line, "\(charset), named \(name ?? "nothing")")
      }
    }
  }

  func testUtf16ShowsInItsDigitsAndLineEnds() throws {
    for language in ["ru", "fr", "ar", "zh", "ja", "ko", "th"] {
      let film = SubtitleFiles.film(language)
      for charset in ["utf-16le", "utf-16be"] {
        let file = try written(film, charset)
        for name in [nil, charset, "UTF-16", "windows-1252"] {
          XCTAssertTrue(read(file, charset: name) == film, "\(language) in \(charset), named \(name ?? "nothing")")
        }
      }
    }
    // Half a letter at the end, as in a file that was cut off.
    XCTAssertEqual(read(Data("1\r\nHello\r\n".utf16.flatMap { [UInt8($0), 0] } + [0x41])), "1\r\nHello\r\n")
  }

  /// What the viewer has set holds for every file, also for one that is plainly UTF-8.
  func testUtf8GoesBeforeAName() {
    for language in ["ru", "fr", "zh"] {
      let film = SubtitleFiles.film(language)
      for name in [nil, "utf-8", "UTF8", "windows-1251", "gbk", "klingon"] {
        XCTAssertTrue(read(Data(film.utf8), charset: name) == film, "\(language), named \(name ?? "nothing")")
      }
    }
  }

  func testUtf8WithAFewBrokenLettersStaysUtf8() {
    let film = SubtitleFiles.film("ru")
    let broken = Data(film.utf8.prefix(1001)) + [0xFF] + Data(film.utf8.dropFirst(1002))
    for name in [nil, "windows-1251"] {
      let text = read(broken, charset: name)
      XCTAssertEqual(text?.contains("Поезд опоздал"), true)
      XCTAssertEqual(text?.contains("\u{FFFD}"), true)
    }
  }

  func testAFewBrokenBytesDontCostTheFile() throws {
    let table: [(language: String, charset: String, byte: UInt8)] = [
      ("ru", "windows-1251", 0x98), ("fr", "windows-1252", 0x81), ("zh", "gb18030", 0xFF), ("zh-Hant", "big5", 0xFF),
    ]
    for row in table {
      let film = SubtitleFiles.film(row.language)
      let line = try XCTUnwrap(SubtitleFiles.sentences[row.language]?.first)
      let file = try written(line, row.charset) + [row.byte, 0x0A] + written(film, row.charset)
      for name in [nil, row.charset] {
        let text = read(file, charset: name)
        XCTAssertTrue(text == line + "\u{FFFD}\n" + film, "\(row.language), named \(name ?? "nothing")")
      }
    }
  }

  /// Files give the narrow name of an encoding, and use the letters of the wide one.
  func testTheWiderEncodingIsReadUnderTheNarrowName() {
    let table: [(name: String, bytes: [UInt8], text: String)] = [
      ("iso-8859-1", [0x93, 0x49, 0x74, 0x92, 0x73, 0x94, 0x85], "\u{201C}It\u{2019}s\u{201D}\u{2026}"),
      ("us-ascii", [0x63, 0x61, 0x66, 0xE9], "café"), ("iso-8859-9", [0x93, 0xFE, 0x94], "\u{201C}ş\u{201D}"),
      ("iso-8859-8", [0x93, 0xE0, 0x94], "\u{201C}א\u{201D}"), ("gb2312", [0x87, 0xE5], "囧"), ("gbk", [0x80], "€"),
      ("big5", [0xF9, 0xD6], "碁"), ("shift_jis", [0x87, 0x40], "①"), ("euc-kr", [0x8C, 0x63], "똠"),
    ]
    for row in table {
      XCTAssertEqual(read(Data(row.bytes), charset: row.name), row.text, row.name)
    }
  }

  func testANameThatNobodyKnowsIsAsGoodAsNone() throws {
    let film = SubtitleFiles.film("ru")
    let file = try written(film, "windows-1251")
    for name in ["klingon", "", " ", "utf-8", "utf-16", "utf-16le", "win1251"] {
      XCTAssertTrue(read(file, charset: name) == film, "named '\(name)'")
    }
  }

  /// A file that can't be in the named encoding is in another one.
  func testANameThatIsWrongIsAsGoodAsNone() throws {
    for times in [1, 20] {
      let film = SubtitleFiles.film("ru", times: times)
      XCTAssertTrue(read(try written(film, "windows-1251"), charset: "shift_jis") == film, "\(times) times")
    }
  }

  /// Foundation takes a lone "£" for the first half of a Japanese letter.
  func testEnglishWithAFewForeignLettersIsWestern() throws {
    let english = [
      "Where were you last night?", "I waited for you at the station until midnight.",
      "The train was late and my phone was dead.", "All right, it doesn't matter now.",
      "Get in the car, we have to go.", "He knows that we took the money.", "Quiet! Somebody is coming up the stairs.",
    ]
    for line in [
      "It cost £50.", "\u{2022} News", "¶ La la la ¶", "Zoë is at the café.", "\u{201C}Really?\u{201D}", "Señor!",
    ] {
      let film = (english + [line] + english).joined(separator: "\r\n")
      XCTAssertEqual(read(try written(film, "windows-1252")), film)
    }
    // However many signs there are: a song has one at both ends of each line.
    for line in ["¶ La la la ¶", "It cost £50.", "20°C, © 2020", "3½ hours."] {
      for every in 1...8 {
        let film = (0..<80).map { $0 % every == 0 ? line : english[$0 % 7] }.joined(separator: "\r\n")
        XCTAssertTrue(read(try written(film, "windows-1252")) == film, "\(line) in one line of \(every)")
      }
    }
    // The way word processors write it, with a curly sign in every line.
    let curly = "\u{201C}I don\u{2019}t know\u{2026}\u{201D}\r\n\u{2013} That\u{2019}s all you\u{2019}ve got?\r\n"
    let film = String(repeating: curly, count: 100)
    XCTAssertTrue(read(try written(film, "windows-1252")) == film)
  }

  func testPlainLettersStayAsTheyAre() {
    let plain = Data("1\r\n00:00:01,000 --> 00:00:02,000\r\nHello!\r\n".utf8)
    for name in [nil, "utf-8", "windows-1251", "shift_jis", "klingon"] {
      XCTAssertEqual(SubtitleCharset.utf8(plain, charset: name), plain)
      XCTAssertEqual(SubtitleCharset.utf8(Data(), charset: name), Data())
    }
  }

  func testWhatIsNoTextIsRefused() {
    var random = SplitMix(state: 7)
    let noise = (0..<4000).map { _ in UInt8.random(in: 0...255, using: &random) }
    let starts: [[UInt8]] = [
      [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A], [0x1F, 0x8B, 0x08], [0x50, 0x4B, 0x03, 0x04],
      [0x00, 0x00, 0x00, 0x20, 0x66, 0x74, 0x79, 0x70],
    ]
    for start in starts {
      // In the second of them every byte is a letter.
      for name in [nil, "koi8-r", "utf-16le"] {
        XCTAssertNil(SubtitleCharset.utf8(Data(start + noise), charset: name))
      }
    }
  }

  /// A piece of a larger block of bytes counts from where it begins there.
  func testAPieceOfLargerDataIsReadLikeAWhole() throws {
    let film = SubtitleFiles.film("el")
    let marked = Data([0xEF, 0xBB, 0xBF]) + Data(film.utf8)
    for file in [try written(film, "windows-1253"), try written(film, "utf-16le"), marked] {
      XCTAssertTrue(read((Data([0x41]) + file).dropFirst()) == film)
    }
  }

  /// All of a file with megabytes of effects would take seconds, and many times its size in memory.
  func testTheFirstLinesTellTheEncoding() throws {
    for lineEnd in ["\r\n", "\r"] {
      let start = SubtitleFiles.film("ru").replacingOccurrences(of: "\r\n", with: lineEnd)
      let rest = SubtitleFiles.film("el", times: 100).replacingOccurrences(of: "\r\n", with: lineEnd)
      for charset in ["windows-1253", "utf-8"] {
        for name in [nil, "shift_jis"] {
          let text = read(try written(start, "windows-1251") + written(rest, charset), charset: name)
          XCTAssertTrue(text?.hasPrefix(start) == true, "before \(charset), named \(name ?? "nothing")")
        }
      }
    }
  }

  /// Effects can put kilobytes of numbers before the words of a line.
  func testWordsFarInsideALongLineAreFound() throws {
    let numbers = String(repeating: "100 0 ", count: 1500)
    for (language, charset) in [("ru", "utf-8"), ("ru", "windows-1251"), ("fr", "windows-1252"), ("zh", "gb18030")] {
      let film = SubtitleFiles.film(language, times: 5)
        .replacingOccurrences(of: ",500\r\n", with: ",500\r\n" + numbers)
      XCTAssertTrue(read(try written(film, charset)) == film, "\(language) in \(charset)")
    }
  }

  func testALargeFileIsReadInGoodTime() throws {
    let film = SubtitleFiles.film("ru", times: 400)
    let file = try written(film, "windows-1251")
    for name in [nil, "shift_jis"] {
      var text: String?
      XCTAssertLessThan(cpuSeconds { text = read(file, charset: name) }, 1, "named \(name ?? "nothing")")
      XCTAssertTrue(text == film, "named \(name ?? "nothing")")
    }
  }

  private func read(_ file: Data, charset: String? = nil) -> String? {
    SubtitleCharset.utf8(file, charset: charset).flatMap { String(data: $0, encoding: .utf8) }
  }

  private func written(_ text: String, _ charset: String) throws -> Data {
    let found = CFStringConvertIANACharSetNameToEncoding(charset as CFString)
    let encoding = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(found))
    return try XCTUnwrap(text.data(using: encoding), "it can't be written in \(charset)")
  }
}
