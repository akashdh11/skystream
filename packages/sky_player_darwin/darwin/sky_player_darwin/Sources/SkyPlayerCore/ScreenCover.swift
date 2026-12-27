import Foundation

/// Which quality is enough for a screen: the smallest one that covers it. More lines than the screen has cost only
/// heat. The largest one below the screen would be too little: a Mac or a big iPad would stay at 1080p where there is 4K.
///
/// Everything is counted in the lines of a 16:9 picture, since a wide film calls itself 804 lines where others say 1080.
public enum ScreenCover {
  /// Nobody sees the difference in the last fifth, and 1080p is enough for an iPhone.
  private static let share = 0.8
  /// The best that most streams have.
  private static let usual = 1080

  /// How high a picture gets on a screen, whichever way it is held. In pixels, as the screen is.
  public static func lines(ofScreen width: Double, _ height: Double) -> Int? {
    guard width.isFinite, height.isFinite, min(width, height) >= 1 else { return nil }
    let (short, long) = (min(width, height), max(width, height))
    return Int(min(short, long * 9 / 16).rounded())
  }

  /// How high a picture gets in a view of this size, in pixels, where all of it shows.
  public static func lines(ofView width: Double, _ height: Double) -> Int? {
    guard width.isFinite, height.isFinite, min(width, height) >= 1 else { return nil }
    return Int(min(height, width * 9 / 16).rounded())
  }

  /// Whether a picture of so many lines needs more than 1080p.
  static func needsMoreThanUsual(_ lines: Int) -> Bool { Double(lines) * share > Double(usual) }

  /// The height that no picture has to exceed. Nil: no limit, for none is enough, or nobody knows the screen.
  ///
  /// `pictures` are the qualities there are. Before anybody knows them it is 1080 for a screen that this covers.
  public static func height(of pictures: [(width: Int?, height: Int)], for screen: Int?) -> Int? {
    guard let screen else { return nil }
    let enough = Double(screen) * share
    guard !pictures.isEmpty else { return needsMoreThanUsual(screen) ? nil : usual }
    let all = pictures.map { (lines: lines(ofPicture: $0.width, $0.height), height: $0.height) }
    guard let least = all.map(\.lines).filter({ Double($0) >= enough }).min() else { return nil }
    return all.filter { $0.lines <= least }.map(\.height).max()
  }

  private static func lines(ofPicture width: Int?, _ height: Int) -> Int {
    guard let width, width > 0 else { return height }
    let (short, long) = (Double(min(width, height)), Double(max(width, height)))
    return Int(max(short, long * 9 / 16).rounded())
  }
}
