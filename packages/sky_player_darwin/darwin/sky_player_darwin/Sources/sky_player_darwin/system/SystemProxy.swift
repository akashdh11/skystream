import CFNetwork
import Foundation

/// The proxy that the viewer, or whoever looks after their network, has set for this device.
enum SystemProxy {
  /// Whether what goes to `url` is to go through one. `URLSession` does so by itself, a plain connection doesn't.
  static func liesBefore(_ url: URL) -> Bool {
    guard let settings = CFNetworkCopySystemProxySettings()?.takeRetainedValue(),
      let proxies = CFNetworkCopyProxiesForURL(url as CFURL, settings).takeRetainedValue() as? [[CFString: Any]]
    else { return false }
    return proxies.contains { $0[kCFProxyTypeKey] as? String != kCFProxyTypeNone as String }
  }
}
