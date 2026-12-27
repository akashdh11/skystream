import XCTest

@testable import SkyPlayerCore

final class LogSecretsTests: XCTestCase {
  /// As AetherEngine does it with what it was given.
  private func written(_ line: String, for url: URL) -> String {
    LogSecrets.of(url).reduce(line) { $0.replacingOccurrences(of: $1, with: "-") }
  }

  func testNoFormOfAnAddressIsLeftInALine() throws {
    let addresses = [
      "https://private.example:8443/private/private/private.mkv?private=private&a=1#private",
      "http://private.example/private%20one/private%20two.mp4", "https://private.example/?private",
      "http://private.example",
      "https://private:private@private.example/private/", "file:///private/Movies/private%20one.mkv",
      "https://private.example/%D1%84/private.m3u8", "http://192.168.1.77:81/private",
    ]
    for address in addresses {
      let url = try XCTUnwrap(URL(string: address))
      let query = url.query(percentEncoded: true) ?? ""
      let forms = [
        url.absoluteString, url.path(percentEncoded: true) + "?" + query, url.path(percentEncoded: false),
        url.lastPathComponent, query, "\(url.host() ?? ""):81",
        // What a playlist there names.
        url.deletingLastPathComponent().appending(path: "seg-1.ts").absoluteString,
      ]
      for form in forms {
        let line = written("load url=\(form) startPos=nil", for: url)
        XCTAssertFalse(line.contains("private") || line.contains("192.168"), address)
        XCTAssertTrue(line.hasPrefix("load url=") && line.hasSuffix(" startPos=nil"), "\(address): \(line)")
      }
    }
  }

  /// Each part under a word of its own, so that none is covered by another. The engine also writes the last part alone.
  func testEachPartIsTakenOutByItself() throws {
    let addresses = [
      "https://user1:pass1@host1.example/folder1/token1/", "https://host1.example/folder1/token%201/",
      "https://host1.example/folder1/token1.m3u8?query1=1#mark1", "https://host1.example/token1//",
    ]
    for address in addresses {
      let url = try XCTUnwrap(URL(string: address))
      for form in [url.lastPathComponent, url.path, url.path(percentEncoded: true), url.absoluteString] {
        let line = written("load url=\(form) startPos=nil", for: url)
        XCTAssertNil(line.firstMatch(of: #/user1|pass1|host1|folder1|token|query1|mark1/#), "\(address): \(line)")
      }
    }
  }

  /// The engine takes the first of them that fits.
  func testTheLongestComesFirstAndNoneBlacksOutOrdinaryWords() throws {
    for address in ["https://a.io/hls/1.ts?b=2", "https://film.example/a/a/a", "http://[::1]:80/", "file:///a", "a:"] {
      let secrets = LogSecrets.of(try XCTUnwrap(URL(string: address)))
      XCTAssertEqual(secrets.map(\.utf8.count), secrets.map(\.utf8.count).sorted(by: >), address)
      XCTAssertEqual(Set(secrets).count, secrets.count, address)
      XCTAssertTrue(secrets.allSatisfy { $0.utf8.count >= 4 }, address)
      XCTAssertFalse(
        secrets.contains { ["http", "https", "https://", "http://", "file", "file:///"].contains($0) }, address)
    }
  }
}
