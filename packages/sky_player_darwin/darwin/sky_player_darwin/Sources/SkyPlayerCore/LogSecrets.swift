import Foundation

/// What of an address must not stand in a log line. AetherEngine writes the address of whatever it opens into the
/// system's log, whole or its last part alone, and takes out only what `EngineLog.registerSecret` was given, letter by
/// letter. The host and the folder are in it for the sake of what a playlist names beside itself.
public enum LogSecrets {
  public static func of(_ url: URL) -> [String] {
    let paths = [url.path(percentEncoded: true), url.path(percentEncoded: false)]
    var parts = [
      url.absoluteString, url.host(percentEncoded: true), url.host(percentEncoded: false),
      url.user(percentEncoded: true),
      url.password(percentEncoded: true), url.query(percentEncoded: true), url.fragment(percentEncoded: true),
    ].compactMap(\.self)
    for path in paths {
      // One that ends in "/" is written without it too, and its last part is then a folder.
      let bare = path.replacing(#/\/+$/#, with: "")
      let name = bare.lastIndex(of: "/").map { bare.index(after: $0) } ?? bare.startIndex
      parts += [path, bare, String(bare[..<name]), String(bare[name...])]
    }
    // The engine takes nothing shorter: it would black out ordinary words.
    return Set(parts.filter { $0.utf8.count >= 4 }).sorted { ($0.utf8.count, $0) > ($1.utf8.count, $1) }
  }
}
