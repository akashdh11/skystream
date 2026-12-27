import XCTest

@testable import SkyPlayerCore

final class TaggedTextTests: XCTestCase {
  func testTheTagsBecomeTheSameSpansAsOverrides() {
    let yellow: UInt32 = 0xFFFF_FF00
    let table: [(String, [SkyCueSpan])] = [
      ("<i>a</i>b", [SkyCueSpan("a", italic: true), SkyCueSpan("b")]),
      ("<b>a</b><u>b</u>", [SkyCueSpan("a", bold: true), SkyCueSpan("b", underline: true)]),
      ("<B><I>a</I>b</B>", [SkyCueSpan("a", bold: true, italic: true), SkyCueSpan("b", bold: true)]),
      // Closed in the wrong order, twice, or not at all.
      ("<i><b>a</i>b</b>", [SkyCueSpan("a", bold: true, italic: true), SkyCueSpan("b", bold: true)]),
      ("<i><i>a</i>b</i></i>c<i>d", [SkyCueSpan("ab", italic: true), SkyCueSpan("c"), SkyCueSpan("d", italic: true)]),
      ("<i.loud>a</i>b", [SkyCueSpan("a", italic: true), SkyCueSpan("b")]),
      ("<c.yellow>a</c>b", [SkyCueSpan("a", textArgb: yellow), SkyCueSpan("b")]),
      ("<c.loud.yellow.bg_blue>a<c>b</c></c>c", [SkyCueSpan("ab", textArgb: yellow), SkyCueSpan("c")]),
      ("<c.bg_yellow>a</c>", [SkyCueSpan("a")]),
      (##"<font color="#ffff00">a</font>b"##, [SkyCueSpan("a", textArgb: yellow), SkyCueSpan("b")]),
      ("<font face='Arial' color='Yellow'>a</font>", [SkyCueSpan("a", textArgb: yellow)]),
      ("<font color=ffff00>a<font color=red>b</font>c", [
        SkyCueSpan("a", textArgb: yellow), SkyCueSpan("b", textArgb: 0xFFFF_0000), SkyCueSpan("c", textArgb: yellow),
      ]),
      ("<font size=20>a</font>", [SkyCueSpan("a")]), (#"<font face="Arial Black">a</font>"#, [SkyCueSpan("a")]),
      ("a <b <i>c</i>", [SkyCueSpan("a <b "), SkyCueSpan("c", italic: true)]),
    ]
    for (text, spans) in table {
      XCTAssertEqual(TaggedText.text(text).spans, spans, text)
    }
  }

  func testOtherTagsGoAndTheirTextStays() {
    let table = [
      ("<v Maria>Hello</v>", "Hello"), ("<v.loud Maria>Hello", "Hello"), ("<lang en-GB>Hello</lang>", "Hello"),
      ("Hel<00:00:01.500>lo", "Hello"), ("<c><00:01.500>Hello</c>", "Hello"), ("Hello<br/>", "Hello"),
    ]
    for (text, plain) in table {
      XCTAssertEqual(TaggedText.text(text).spans, [SkyCueSpan(plain)], text)
    }
  }

  func testWhatIsNoTagIsText() {
    for text in [
      "I <3 you", "I <3 you > me", "a < b", "a <b", "1 < 2 > 1", "<", "<>", "a > b", "{a}", "{", "R&B", "&", "& ;",
      "&nope;", "&#;", "&#xZZ;", "&#xD800;", "&#99999999999;",
    ] {
      XCTAssertEqual(TaggedText.text(text).spans, [SkyCueSpan(text)], text)
    }
  }

  func testNamedLettersAreSpeltOut() {
    let table = [
      ("R&amp;B", "R&B"), ("1 &lt; 2 &gt; 1", "1 < 2 > 1"), ("a&nbsp;b", "a\u{A0}b"),
      ("&lrm;a&rlm;", "\u{200E}a\u{200F}"),
      ("&quot;a&quot; &apos;b&apos;", "\"a\" 'b'"), ("it&#39;s", "it's"), ("it&#x2019;s", "it\u{2019}s"),
      // Once only.
      ("&amp;lt;i&amp;gt;", "&lt;i&gt;"), ("&lt;i&gt;a", "<i>a"),
    ]
    for (text, plain) in table {
      XCTAssertEqual(TaggedText.text(text).spans, [SkyCueSpan(plain)], text)
    }
  }

  func testSubRipsPlaceIsTaken() {
    XCTAssertEqual(
      TaggedText.text(#"{\an8}<i>Hello</i>"#),
      CueText(spans: [SkyCueSpan("Hello", italic: true)], placement: .top))
    XCTAssertEqual(TaggedText.text("Hello\nthere\n"), CueText(spans: [SkyCueSpan("Hello\nthere")]))
  }

  func testAHugeTextIsReadInOneGo() {
    for piece in ["<", "<i", "<i>a", "&", "&amp", "{\\"] {
      let text = String(repeating: piece, count: 40_000)
      XCTAssertLessThan(cpuSeconds { _ = TaggedText.text(text) }, 3, piece)
    }
  }
}
