import XCTest

@testable import SkyPlayerCore

final class TrackLanguageTests: XCTestCase {
  func testEveryWayToWriteALanguageGivesItsCode() {
    let table: [(code: String, tags: [String])] = [
      ("en", ["en", "eng", "EN", "Eng", "en-US", "en_GB", "english", "English"]),
      ("de", ["de", "ger", "deu", "de-AT", "GER", "German"]), ("fr", ["fr", "fre", "fra", "fr-CA", "French"]),
      ("es", ["es", "spa", "es-419", "Spanish"]), ("pt", ["pt", "por", "pt-BR", "pt_PT", "Portuguese"]),
      ("it", ["it", "ita", "Italian"]), ("nl", ["nl", "dut", "nld", "Dutch"]), ("ru", ["ru", "rus", "Russian"]),
      ("uk", ["uk", "ukr", "Ukrainian"]), ("pl", ["pl", "pol", "Polish"]), ("cs", ["cs", "cze", "ces", "Czech"]),
      ("sk", ["sk", "slo", "slk", "Slovak"]), ("ro", ["ro", "rum", "ron", "Romanian"]),
      ("el", ["el", "gre", "ell", "Greek"]), ("tr", ["tr", "tur", "Turkish"]), ("sv", ["sv", "swe", "Swedish"]),
      ("nb", ["nb", "nob", "no", "nor", "Norwegian"]), ("da", ["da", "dan", "Danish"]),
      ("fi", ["fi", "fin", "Finnish"]), ("hu", ["hu", "hun", "Hungarian"]), ("is", ["is", "ice", "isl"]),
      ("ar", ["ar", "ara", "ar-EG", "Arabic"]), ("he", ["he", "heb", "iw", "Hebrew"]),
      ("fa", ["fa", "per", "fas", "Persian", "Farsi"]), ("hi", ["hi", "hin", "hi-IN", "Hindi"]),
      ("bn", ["bn", "ben", "Bengali"]), ("ta", ["ta", "tam", "ta-IN", "Tamil"]), ("te", ["te", "tel", "Telugu"]),
      ("ml", ["ml", "mal", "Malayalam"]), ("kn", ["kn", "kan", "Kannada"]), ("mr", ["mr", "mar", "Marathi"]),
      ("gu", ["gu", "guj", "Gujarati"]), ("pa", ["pa", "pan", "Punjabi"]), ("ur", ["ur", "urd", "Urdu"]),
      ("zh", ["zh", "chi", "zho", "cmn", "zh-Hant-TW", "zh_CN", "Chinese"]), ("ja", ["ja", "jpn", "Japanese"]),
      ("ko", ["ko", "kor", "Korean"]), ("th", ["th", "tha", "Thai"]), ("vi", ["vi", "vie", "Vietnamese"]),
      ("id", ["id", "ind", "in", "Indonesian"]), ("ms", ["ms", "may", "msa", "Malay"]),
      ("fil", ["fil", "tl", "tgl", "Tagalog"]), ("eu", ["eu", "baq", "eus"]), ("sq", ["sq", "alb", "sqi"]),
      ("hy", ["hy", "arm", "hye"]), ("ka", ["ka", "geo", "kat"]), ("mk", ["mk", "mac", "mkd"]),
      ("my", ["my", "bur", "mya"]), ("cy", ["cy", "wel", "cym"]), ("bo", ["bo", "tib", "bod"]),
    ]
    for (code, tags) in table {
      for tag in tags {
        XCTAssertEqual(TrackLanguage(tag)?.code, code, tag)
      }
    }
  }

  func testWhatNamesNoLanguageIsNone() {
    for tag in [
      nil, "", " ", "-", "und", "mis", "mul", "zxx", "UND", "xx", "xyz", "Stereo", "Commentary", "5.1", "e", "日本語",
    ] {
      XCTAssertNil(TrackLanguage(tag), tag ?? "nil")
    }
  }

  func testTheSameTagIsTheSameHoweverItIsWritten() {
    for (one, other) in [("pt-BR", "pt_br"), ("pt-BR", "por-BR"), ("en", "eng"), ("zh-Hant-TW", "ZH-hant-tw")] {
      XCTAssertEqual(TrackLanguage(one), TrackLanguage(other), other)
    }
    for (one, other) in [("pt-BR", "pt"), ("pt-BR", "pt-PT"), ("zh-Hant", "zh-Hans"), ("en", "de")] {
      XCTAssertNotEqual(TrackLanguage(one), TrackLanguage(other), other)
    }
  }

  func testALabelTellsItsLanguageInEnglish() {
    let table: [(label: String, code: String?)] = [
      ("Hindi DD 5.1", "hi"), ("English (SDH)", "en"), ("[Tamil] AAC", "ta"), ("Dolby Digital Plus, French", "fr"),
      ("Latin American Spanish", "es"), ("AC3-Telugu-640kbps", "te"), ("ENGLISH", "en"), ("", nil), ("Stereo", nil),
      ("Track 1", nil), ("Director's commentary", nil), ("Signs & Songs", nil),
      // Short words are codes as well: "no", "is", "it", "to", "ass", "min".
      ("is it no to go", nil), ("ASS min", nil),
    ]
    for (label, code) in table {
      XCTAssertEqual(TrackLanguage(namedIn: label)?.code, code, label)
    }
  }
}
