import Foundation

/// A language as files and settings write it: `en`, `eng`, `en-US`, `English`. The same tag is equal however it is
/// written.
struct TrackLanguage: Equatable {
  /// The language alone: `pt` for `pt-BR`. Three letters where it has no two.
  let code: String
  /// All of the tag, with the script and the region.
  let tag: String

  /// Nil where it names no language, as `und` and `mul` don't.
  init?(_ text: String?) {
    guard let text else { return nil }
    // Foundation knows the old codes too, and the English names if they begin with a capital letter.
    tag = Locale.canonicalLanguageIdentifier(from: text.capitalized)
    code = tag.prefix { $0 != "-" }.lowercased()
    guard Locale.LanguageCode(code).isISOLanguage, !["und", "mis", "mul", "zxx"].contains(code) else { return nil }
  }

  /// The language that a label such as "Hindi DD 5.1" names in English.
  init?(namedIn label: String) {
    // Short words are codes too ("no", "it"), and "Latin" is a script or a continent.
    let words = label.split { !$0.isLetter }.filter { $0.count > 3 && $0.lowercased() != "latin" }
    guard let language = words.lazy.compactMap({ TrackLanguage(String($0)) }).first else { return nil }
    self = language
  }
}
