import Foundation

/// The headers that go out for a source, on every route and in our own fetcher.
public enum RequestHeaders {
  /// What a player says itself, beside the conditions (`If-…`). With a source's own `Range` every seek would get the
  /// bytes of another place.
  private static let playersOwn: Set<String> = ["range", "host", "content-length", "connection", "accept-encoding"]

  /// Where AetherEngine fetches itself, it gives these to the source's own host alone: not behind a redirect, and not
  /// with segments elsewhere.
  private static let credentials: Set<String> = [
    "authorization", "proxy-authorization", "cookie", "x-emby-token", "x-emby-authorization", "x-mediabrowser-token",
    "x-plex-token", "x-api-key", "api-key", "x-profile-token",
  ]

  /// The characters HTTP allows in a header's name.
  private static let nameCharacters = Set(
    "!#$%&'*+-.^_`|~0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz".utf8)

  /// None for a file or a torrent, which come from this device, nor for a live protocol.
  public static func fields(for source: SkySource) -> [String: String] {
    source.kind == .remote ? fields(source.headers, to: source.url) : [:]
  }

  public static func fields(for subtitle: SkySubtitle) -> [String: String] {
    fields(subtitle.headers, to: subtitle.url)
  }

  /// Whether one of them is a header AetherEngine keeps from other hosts.
  public static func holdCredentials(for source: SkySource) -> Bool {
    fields(for: source).keys.contains { credentials.contains($0.lowercased()) }
  }

  public static func holdCookie(for source: SkySource) -> Bool {
    fields(for: source).contains { $0.key.lowercased() == "cookie" }
  }

  private static func fields(_ headers: [String: String], to url: URL) -> [String: String] {
    guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return [:] }
    var sent: [String: (name: String, value: String)] = [:]
    // A dictionary has another order in every run. Sorted, it is always the same one of two spellings that goes out.
    for (name, value) in headers.sorted(by: { $0.key < $1.key }) where goesOut(name, value) {
      sent[name.lowercased()] = (name, value)
    }
    return Dictionary(uniqueKeysWithValues: sent.values.map { ($0.name, $0.value) })
  }

  private static func goesOut(_ name: String, _ value: String) -> Bool {
    let known = name.lowercased()
    guard !playersOwn.contains(known), !known.hasPrefix("if-") else { return false }
    guard !name.isEmpty, name.utf8.allSatisfy(nameCharacters.contains) else { return false }
    // By bytes: Swift takes a CRLF for one character, which is neither a CR nor an LF.
    return !value.utf8.contains { $0 == 0 || $0 == 10 || $0 == 13 } && !value.allSatisfy(\.isWhitespace)
  }
}
