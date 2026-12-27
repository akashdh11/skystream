import Foundation

/// What a track's title says that its flags may not: many files have it in the words alone. The desktop's engine goes by
/// the same ones.
public enum TrackTitle {
  /// In English, German, Spanish, French, Portuguese, Polish, Russian and more.
  public static func isCommentary(_ title: String) -> Bool {
    title.contains(#/[ck]omm?ent|коммент/#.ignoresCase())
  }

  /// "Signs & Songs" is what a dubbed film leaves in its own language. With the dialogue in it too, it is for those who
  /// don't hear the dub.
  public static func isForced(_ title: String) -> Bool {
    let words = title.lowercased().split { !$0.isLetter && !$0.isNumber }
    func has(_ names: Set<Substring>, not before: Set<Substring>) -> Bool {
      words.indices.contains { names.contains(words[$0]) && ($0 == 0 || !before.contains(words[$0 - 1])) }
    }
    if has(["forced"], not: ["no", "non", "not"]) { return true }
    return words.contains("signs") && !has(["full", "dialog", "dialogs", "dialogue", "dialogues"], not: ["no"])
  }

  /// `text` without the blanks around it. Nil when nothing is left.
  public static func named(_ text: String?) -> String? {
    let name = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    return name.isEmpty ? nil : name
  }

  /// The tag as the source has it. Nil when it names no language.
  public static func language(_ tag: String?) -> String? {
    named(tag).flatMap { $0.lowercased() == "und" ? nil : $0 }
  }
}
