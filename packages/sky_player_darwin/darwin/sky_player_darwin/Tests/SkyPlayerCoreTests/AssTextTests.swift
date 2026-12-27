import XCTest

@testable import SkyPlayerCore

final class AssTextTests: XCTestCase {
  func testAnEventGivesTheTextBehindItsEighthComma() {
    let table = [
      (#"12,0,Default,,0,0,0,,Yes, really, he said."#, "Yes, really, he said."),
      (#"3,1,Sign,Maria,10,10,20,Scroll up;0;0;10,Hello"#, "Hello"),
      ("4,0,Default,,0,0,0,,", ""),
      // The text may begin with a mark that joins the comma to one letter.
      ("5,0,Default,,0,0,0,,\u{0E34}\u{0E19}", "\u{0E34}\u{0E19}"),
      // No event: nothing of it may get lost.
      ("no commas here", "no commas here"),
      ("One, two, three, four, five, six, seven, eight, 9.", "One, two, three, four, five, six, seven, eight, 9."),
      ("10, 9, 8, 7, 6", "10, 9, 8, 7, 6"),
    ]
    for (line, text) in table {
      XCTAssertEqual(AssText.event(line).spans.map(\.text).joined(), text, line)
    }
  }

  func testAnOverrideLastsUntilItIsTakenBack() {
    let table: [(String, [SkyCueSpan])] = [
      (#"{\b1}a{\b0}b"#, [SkyCueSpan("a", bold: true), SkyCueSpan("b")]),
      (#"{\i1}a{\i}b"#, [SkyCueSpan("a", italic: true), SkyCueSpan("b")]),
      (#"a{\u1}b"#, [SkyCueSpan("a"), SkyCueSpan("b", underline: true)]),
      (
        #"{\b1}a{\i1\u1}b{\b0}c"#,
        [
          SkyCueSpan("a", bold: true), SkyCueSpan("b", bold: true, italic: true, underline: true),
          SkyCueSpan("c", italic: true, underline: true),
        ]
      ),
      (#"{\b1\i1\c&HFF&}a{\r}b"#, [SkyCueSpan("a", bold: true, italic: true, textArgb: 0xFFFF_0000), SkyCueSpan("b")]),
      (#"{\u1}a{\rAlternate}b"#, [SkyCueSpan("a", underline: true), SkyCueSpan("b")]),
      // Weights: the usual letters have 400, bold ones 700.
      (#"{\b700}a{\b400}b"#, [SkyCueSpan("a", bold: true), SkyCueSpan("b")]),
      (#"{\ b1 }a"#, [SkyCueSpan("a", bold: true)]),
    ]
    for (text, spans) in table {
      XCTAssertEqual(AssText.text(text).spans, spans, text)
    }
  }

  func testColoursAreWrittenBlueGreenRed() {
    let table: [(String, UInt32?)] = [
      (#"{\c&H0000FF&}"#, 0xFFFF_0000), (#"{\1c&HFF0000&}"#, 0xFF00_00FF), (#"{\c&H1A2B3C&}"#, 0xFF3C_2B1A),
      // FFmpeg leaves out zeros at the front, some files the signs around the number, others add how clear it is.
      (#"{\c&HFFFF&}"#, 0xFFFF_FF00), (#"{\c&H0&}"#, 0xFF00_0000), (#"{\c&H00ff00}"#, 0xFF00_FF00),
      (#"{\cH0000FF&}"#, 0xFFFF_0000), (#"{\c&H800000FF&}"#, 0xFFFF_0000),
      // The outline and the shadow have colours of their own.
      (#"{\2c&HFF&\3c&HFF&\4c&HFF&}"#, nil), (#"{\c&HFF&\c}"#, nil), (#"{\c&HFF&}{\1c}"#, nil),
    ]
    for (override, colour) in table {
      XCTAssertEqual(AssText.text(override + "a").spans, [SkyCueSpan("a", textArgb: colour)], override)
    }
  }

  func testTheFirstAlignmentGivesThePlace() {
    let table: [(String, SkyCuePlacement)] = [
      ("", .bottom), (#"{\an1}"#, .bottom), (#"{\an2}"#, .bottom), (#"{\an3}"#, .bottom), (#"{\an4}"#, .middle),
      (#"{\an5}"#, .middle), (#"{\an6}"#, .middle), (#"{\an7}"#, .top), (#"{\an8}"#, .top), (#"{\an9}"#, .top),
      // The old way: 4 more for the top, 8 more for the middle. 4 and 8 themselves are taken for 5.
      (#"{\a1}"#, .bottom), (#"{\a2}"#, .bottom), (#"{\a3}"#, .bottom), (#"{\a4}"#, .top), (#"{\a5}"#, .top),
      (#"{\a6}"#, .top), (#"{\a7}"#, .top), (#"{\a8}"#, .top), (#"{\a9}"#, .middle), (#"{\a10}"#, .middle),
      (#"{\a11}"#, .middle), (#"{\an8\an2}"#, .top), (#"{\a6}{\an5}"#, .top), (#"{\an0}"#, .bottom),
      (#"{\alpha&HFF&}"#, .bottom), (#"{\pos(320,20)}"#, .bottom),
    ]
    for (override, placement) in table {
      XCTAssertEqual(AssText.text(override + "a").placement, placement, override)
      XCTAssertEqual(AssText.text("a" + override).placement, placement, "behind the text: " + override)
    }
  }

  func testABackslashMakesLineBreaksAndHardSpaces() {
    let table = [
      (#"One\Ntwo\nthree"#, "One\ntwo\nthree"), (#"a\hb"#, "a\u{A0}b"), (#"\{no override\}"#, "{no override}"),
      // As FFmpeg writes a brace and a backslash that were in the text.
      (#"\{{}a}"#, "{a}"), ("C:\\\u{2060}Next", "C:\\\u{2060}Next"), (#"a\"#, #"a\"#), (#"50\50"#, #"50\50"#),
    ]
    for (text, plain) in table {
      XCTAssertEqual(AssText.text(text).spans, [SkyCueSpan(plain)], text)
    }
  }

  func testADrawingHasNoText() {
    let table = [
      (#"{\p1}m 0 0 l 100 0 100 50{\p0}Station"#, "Station"), (#"Station{\p2\an7}m 0 0 l 100 0"#, "Station"),
      (#"{\an7\pos(0,0)\p1}m 0 0 l 100 0 100 50"#, ""), (#"{\p1}m 0 0{\r}l 5 5{\p}Station"#, "Station"),
      (#"{\pos(1,1)}Station"#, "Station"), (#"{\pbo10}Station"#, "Station"),
    ]
    for (text, plain) in table {
      XCTAssertEqual(AssText.text(text).spans.map(\.text).joined(), plain, text)
    }
  }

  func testTagsThatOnlyBeginLikeOursChangeNothing() {
    for tag in [
      #"\bord2"#, #"\be1"#, #"\blur0.6"#, #"\iclip(0,0,320,240)"#, #"\clip(0,0,320,240)"#, #"\alpha&H40&"#,
      #"\1a&H40&"#, #"\fscx120"#, #"\fnBaskerville"#, #"\shad1"#, #"\s1"#, #"\k20"#,
      #"\t(0,500,\b1\i1\c&HFF&)"#, #"\t(0,500,\clip(0,0,9,9)\b1)"#, #"\fad(100,100)"#,
    ] {
      XCTAssertEqual(AssText.text("{\(tag)}a").spans, [SkyCueSpan("a")], tag)
      let both = "{\(tag)\\i1}a"
      XCTAssertEqual(AssText.text(both).spans, [SkyCueSpan("a", italic: true)], both)
    }
  }

  func testABrokenOverrideNeverSwallowsTheTextBehindIt() {
    let table = [
      (#"{\i1Hello there"#, #"{\i1Hello there"#), (#"{\i1Hello {\u0}there"#, #"{\i1Hello there"#),
      ("{}Hello", "Hello"), ("{somebody's note}Hello", "Hello"), (#"{\}Hello"#, "Hello"), (#"{\\}Hello"#, "Hello"),
      (#"{\c&HZZ&}Hello"#, "Hello"), (#"{\pos(10,20}Hello"#, "Hello"), (#"{\t(0,500,\b1}Hello"#, "Hello"),
      (#"{\b99999999999999999999}Hello"#, "Hello"), ("Hello}", "Hello}"), ("Hello{", "Hello{"),
    ]
    for (text, plain) in table {
      XCTAssertEqual(AssText.text(text).spans, [SkyCueSpan(plain)], text)
    }
  }

  func testNeighboursOfOneLookBecomeOneSpan() {
    XCTAssertEqual(
      AssText.text(#"{\k20}Ka{\k30}ra{\i1}{\i0}o{\k10\i1}ke{\fs20} bar"#).spans,
      [SkyCueSpan("Karao"), SkyCueSpan("ke bar", italic: true)])
  }

  func testBlanksAroundTheTextGo() {
    XCTAssertEqual(
      AssText.text(#"{\an8} \N Hello \N{\i1} there {\i0} \N "#).spans,
      [SkyCueSpan("Hello \n"), SkyCueSpan(" there", italic: true)])
    for text in ["", " ", #"\N"#, #"\h"#, #"{\i1} {\i0}\N\h"#, #"{\an8}"#] {
      XCTAssertEqual(AssText.text(text).spans, [], text)
    }
    XCTAssertEqual(AssText.text(#"\hHello"#).spans, [SkyCueSpan("\u{A0}Hello")])
  }

  /// `sub-text/ass`: a line for each event, and each has its own overrides.
  func testTheEventsMpvShowsAreReadOneByOne() {
    let shown = #"{\an8\i1}Up here"# + "\n" + #"{\p1}m 0 0 l 5 5"# + "\n" + #"Down\Nhere"#
    XCTAssertEqual(
      AssText.events(shown),
      [
        CueText(spans: [SkyCueSpan("Up here", italic: true)], placement: .top),
        CueText(spans: [SkyCueSpan("Down\nhere")]),
      ])
    XCTAssertEqual(AssText.events(""), [])
  }

  /// A hostile file has no limit on the length of a line.
  func testAHugeLineIsReadInOneGo() {
    for piece in ["{", #"{\i1"#, #"{\i1}a"#, #"\"#, #"{\t(\t("#, "a"] {
      let text = String(repeating: piece, count: 40_000)
      XCTAssertLessThan(cpuSeconds { _ = AssText.text(text) }, 3, piece)
    }
  }

  // MARK: - what moves

  func testALineMovesByItsTags() {
    func moves(_ text: String, effect: String = "") -> Bool { AssText.moves("0,0,Default,,0,0,0,\(effect),\(text)") }
    for tag in [
      "\\move(1,2,3,4)", "\\t(\\fs30)", "\\t (0,10,\\1c&HFF&)", "\\fad(200,300)", "\\fade(1,2,3,4,5,6,7)", "\\k20",
      "\\K20",
      "\\kf20", "\\ko20", "\\kt5", "\\an8\\blur2\\fad(1,1)",
    ] {
      XCTAssertTrue(moves("Some {\(tag)}words"), tag)
    }
    for tag in ["\\pos(1,2)", "\\an8", "\\frz30", "\\clip(0,0,1,1)", "\\fs20", "\\b1", "t(", "\\fax0.5", "\\fscx120"] {
      XCTAssertFalse(moves("Some {\(tag)}words"), tag)
    }
    // Outside of the braces it is text.
    XCTAssertFalse(moves("C:\\kitchen\\fad(1)"))
    XCTAssertFalse(moves("nothing"))
    XCTAssertTrue(moves("text", effect: "Banner;20;0;50"))
    XCTAssertTrue(moves("text", effect: "Scroll up;0;100;20"))
    XCTAssertFalse(moves("text", effect: "Karaoke"))
    // Of several events in one cue each counts.
    XCTAssertTrue(AssText.moves("0,0,D,,0,0,0,,One\n1,0,D,,0,0,0,,{\\fad(1,1)}Two"))
  }
}
