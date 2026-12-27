import Foundation

/// What a site sends in a film's place, as often as not with status 200: that the link has run out, or that somebody has
/// to sign in.
public enum WebPage {
  /// Enough of an answer to tell one by.
  public static let head = 512

  /// The tags that https://mimesniff.spec.whatwg.org goes by, as far as a page begins with them.
  private static let tags = ["!doctype html", "html", "head", "body", "title", "script", "style", "iframe", "!--"]

  /// `data`: the beginning of an answer. A manifest is XML too, and no page.
  public static func isOne(_ data: Data) -> Bool {
    // One character for each byte, whatever it is.
    let text = String(data.prefix(head).map { Character(UnicodeScalar($0)) }).lowercased()
    let mark = "\u{EF}\u{BB}\u{BF}"
    let page = (text.hasPrefix(mark) ? text.dropFirst(mark.count) : text[...]).drop(while: \.isWhitespace)
    guard page.first == "<" else { return false }
    return tags.contains { tag in
      guard page.dropFirst().hasPrefix(tag) else { return false }
      let next = page.dropFirst(1 + tag.count).first
      return tag == "!--" || next == nil || next == ">" || next == "/" || next?.isWhitespace == true
    }
  }
}
