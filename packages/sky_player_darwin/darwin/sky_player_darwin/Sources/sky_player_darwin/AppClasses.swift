#if DEBUG
  import Foundation
  import ObjectiveC

  /// Looks for what libobjc warns of when an app starts: "Class X is implemented in both A and B". Two FFmpegs in one
  /// app can bring that about.
  enum AppClasses {
    /// `images`: the app's own images, by name. `classes`: how many classes they bring. `twice`: each of these that
    /// another image brings too.
    static func report() -> [String: Any] {
      var count: UInt32 = 0
      let paths = objc_copyImageNames(&count)
      defer { free(paths) }
      let app = Bundle.main.bundlePath
      var holders: [String: [String]] = [:]
      var own: Set<String> = []
      for path in UnsafeBufferPointer(start: paths, count: Int(count)) {
        let image = String(cString: path)
        if image.hasPrefix(app) { own.insert(image) }
        var length: UInt32 = 0
        guard let names = objc_copyClassNamesForImage(path, &length) else { continue }
        defer { free(names) }
        for name in UnsafeBufferPointer(start: names, count: Int(length)) {
          holders[String(cString: name), default: []].append(image)
        }
      }
      let brought = holders.filter { !own.isDisjoint(with: $0.value) }
      return [
        "images": own.map { ($0 as NSString).lastPathComponent }.sorted(),
        "classes": brought.count,
        "twice": brought.filter { $0.value.count > 1 }.map { "\($0.key) in \($0.value.joined(separator: " and "))" },
      ]
    }
  }
#endif
