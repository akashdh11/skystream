import Foundation

/// What iOS keeps of a download that was cut off: an archive with the name of
/// the bytes' file, the site's mark, and the last request. That one it sends
/// again to go on, at the address to which the link had led by then.
///
/// Apple describes none of it. So whatever isn't as expected gives nil, and the
/// download begins anew (lib/common/downloads/package_downloader.dart).
enum KeptDownload {
  /// Not Apple's constant of this name, which says "root".
  private static let root = "NSKeyedArchiveRootObjectKey"
  private static let address = "NSURLSessionDownloadURL"
  private static let requests = [
    "NSURLSessionResumeCurrentRequest", "NSURLSessionResumeOriginalRequest",
  ]

  /// `kept`, with a request for `url` with `headers` in the place of the last
  /// one. The rest stays as it is, the site's mark above all: with that the
  /// system asks for the same film only.
  static func asking(_ url: URL, headers: [String: String], in kept: Data) -> Data? {
    guard let archive = try? NSKeyedUnarchiver(forReadingFrom: kept),
      var parts = archive.decodeObject(
        of: [NSDictionary.self, NSString.self, NSNumber.self, NSData.self],
        forKey: root
      ) as? [String: Any],
      parts[address] is String,
      requests.allSatisfy({ parts[$0] is Data })
    else { return nil }
    var request = URLRequest(url: url)
    for (name, value) in headers {
      request.setValue(value, forHTTPHeaderField: name)
    }
    let sent = archived(request as NSURLRequest)
    parts[address] = url.absoluteString
    for name in requests { parts[name] = sent }
    return archived(parts as NSDictionary)
  }

  private static func archived(_ it: NSObject & NSSecureCoding) -> Data {
    let archive = NSKeyedArchiver(requiringSecureCoding: true)
    archive.encode(it, forKey: root)
    archive.finishEncoding()
    return archive.encodedData
  }
}
