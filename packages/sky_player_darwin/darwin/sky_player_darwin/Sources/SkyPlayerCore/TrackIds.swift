/// The ids of tracks: a letter and a number. `v`, `a` and `t` stand before a number the engine counts its own tracks
/// with, `x` before the place of a side-car file among the source's subtitles.
public enum TrackIds {
  public static func video(_ number: Int) -> String { "v:\(number)" }
  public static func audio(_ number: Int) -> String { "a:\(number)" }
  public static func text(_ number: Int) -> String { "t:\(number)" }
  public static func sideCar(_ index: Int) -> String { "x:\(index)" }

  /// The engine's own number. Nil for a side-car file, and for `auto`, `off` and what is no id of ours.
  public static func engineId(_ id: String) -> Int? { number(in: id, behind: ["v", "a", "t"]) }

  /// The place of a side-car file. Nil for every other id.
  public static func sideCarId(_ id: String) -> Int? { number(in: id, behind: ["x"]) }

  private static func number(in id: String, behind letters: [Character]) -> Int? {
    let digits = id.dropFirst(2)
    guard let letter = id.first, letters.contains(letter), id.dropFirst().first == ":",
      let digit = digits.first, ("0"..."9").contains(digit)
    else { return nil }
    return Int(digits)
  }
}
