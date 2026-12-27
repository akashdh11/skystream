import Flutter
import Security
import UIKit
import TorrServer // Import the generated framework

private let authTokenHeader = "X-TorrServer-Token"

public class FlutterTorrentServerPlugin: NSObject, FlutterPlugin {
  private var serverPort: Int = 0
  private var authToken: String = ""
  /// Starts and stops run one at a time, in the order they were asked for: a
  /// start during a stop waits for it, and two starts can't mint two tokens.
  private let startQueue = DispatchQueue(label: "flutter_torrent_server.start", qos: .userInitiated)
  /// What asks TorrServer. The shared session opens four connections to a host,
  /// and an add waits minutes for a dead magnet: four would hold up every
  /// status.
  private let session: URLSession = {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.httpMaximumConnectionsPerHost = 16
    return URLSession(configuration: configuration)
  }()

  /// Per-launch secret for the embedded server's privileged endpoints.
  ///
  /// The server binds 127.0.0.1 only, so this is not about the network: other
  /// apps on the device share loopback, and without a token any of them could
  /// read the user's torrent list off this app's server.
  private func newAuthToken() -> String {
    var bytes = [UInt8](repeating: 0, count: 32)
    if SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) != errSecSuccess {
      // Fail closed: an empty token is rejected by the server, which locks the
      // privileged endpoints rather than opening them.
      return ""
    }
    return bytes.map { String(format: "%02x", $0) }.joined()
  }
  
  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "flutter_torrent_server", binaryMessenger: registrar.messenger())
    let instance = FlutterTorrentServerPlugin()
    registrar.addMethodCallDelegate(instance, channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "start":
        startServer(result: result)
    case "stop":
        stopServer(result: result)
    case "externalPlayer":
        // The Flutter engine lives as long as the app here, so Dart always
        // stops the server itself.
        result(nil)
    case "addTorrent":
        if let args = call.arguments as? [String: Any], let link = args["link"] as? String {
            addTorrent(link: link, result: result)
        } else {
            result(FlutterError(code: "INVALID_ARGS", message: "Link is required", details: nil))
        }
    case "getTorrentStatus":
        if let args = call.arguments as? [String: Any], let hash = args["hash"] as? String {
            getTorrentStatus(hash: hash, result: result)
        } else {
            result(FlutterError(code: "INVALID_ARGS", message: "Hash is required", details: nil))
        }
    case "getPlatformVersion":
      result("iOS " + UIDevice.current.systemVersion)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// Every start asks the Go server: it returns the running server's port, or
  /// starts one again after a stop. It takes its usual port when that is
  /// free and another when it isn't (another app's TorrServer). A second
  /// engine in this process gets the running port with its own token.
  private func startServer(result: @escaping FlutterResult) {
    startQueue.async {
        let cacheDir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!.path + "/torrent_tmp"
        do {
            try FileManager.default.createDirectory(atPath: cacheDir, withIntermediateDirectories: true, attributes: nil)
            if self.authToken.isEmpty {
                self.authToken = self.newAuthToken()
            }
            let token = self.authToken
            // gobind's (int, error): a BOOL, the port through a pointer, the
            // failure as an NSError (not a Swift throw).
            var port = 0
            var err: NSError?
            if !TorrServerStartTorrentServer(cacheDir, token, &port, &err) {
                let message = err?.localizedDescription ?? "TorrServer did not start"
                DispatchQueue.main.async {
                    result(FlutterError(code: "START_ERROR", message: message, details: nil))
                }
                return
            }
            self.serverPort = port

            DispatchQueue.main.async {
                result(["port": port, "token": token])
            }
        } catch {
            DispatchQueue.main.async {
                result(FlutterError(code: "START_ERROR", message: error.localizedDescription, details: nil))
            }
        }
    }
  }

  /// Stops TorrServer and forgets its port. Answers when Go is through, or
  /// after 10 s: as long as Dart gives a shutdown (`shutDownLimit`).
  private func stopServer(result: @escaping FlutterResult) {
    // Both answers come on the main thread; the first one counts.
    var answered = false
    let answer: () -> Void = {
        if !answered { result(nil) }
        answered = true
    }
    startQueue.async {
        self.serverPort = 0
        TorrServerStopTorrentServer()
        DispatchQueue.main.async(execute: answer)
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 10, execute: answer)
  }

  private func addTorrent(link: String, result: @escaping FlutterResult) {
      guard let url = URL(string: "http://127.0.0.1:\(serverPort)/torrents") else {
          result(FlutterError(code: "URL_ERROR", message: "Invalid server URL", details: nil))
          return
      }
      
      var request = URLRequest(url: url)
      request.httpMethod = "POST"
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.setValue(authToken, forHTTPHeaderField: authTokenHeader)

      // TorrServer answers an add once the torrent's metadata has come, which
      // takes minutes on a cold magnet, or with a 504 when its own 5 minutes
      // (torr/torrent.go) run out: 310 s lets that answer come first.
      // URLRequest's 60 s default gave up first, inside the player's
      // 3-minute rule for torrents.
      request.timeoutInterval = 310

      let body: [String: Any] = ["action": "add", "link": link]
      request.httpBody = try? JSONSerialization.data(withJSONObject: body)
      
      let task = session.dataTask(with: request) { data, response, error in
          if let error = error {
              DispatchQueue.main.async {
                  result(FlutterError(code: "ADD_ERROR", message: error.localizedDescription, details: nil))
              }
              return
          }
          
          if let data = data {
              do {
                   // Parse response to find hash. Response can be List or Object.
                   // Usually it returns the added torrent status/info.
                   if let jsonArray = try JSONSerialization.jsonObject(with: data, options: []) as? [[String: Any]],
                      let first = jsonArray.first,
                      let hash = first["hash"] as? String {
                       DispatchQueue.main.async { result(hash) }
                   } else if let jsonObject = try JSONSerialization.jsonObject(with: data, options: []) as? [String: Any],
                             let hash = jsonObject["hash"] as? String {
                       DispatchQueue.main.async { result(hash) }
                   } else {
                       DispatchQueue.main.async { result(FlutterError(code: "PARSE_ERROR", message: "Could not extract hash", details: String(data: data, encoding: .utf8))) }
                   }
              } catch {
                  DispatchQueue.main.async {
                      result(FlutterError(code: "JSON_ERROR", message: error.localizedDescription, details: nil))
                  }
              }
          }
      }
      task.resume()
  }

  private func getTorrentStatus(hash: String, result: @escaping FlutterResult) {
      guard let url = URL(string: "http://127.0.0.1:\(serverPort)/torrents") else {
          result(FlutterError(code: "URL_ERROR", message: "Invalid server URL", details: nil))
          return
      }
      
      var request = URLRequest(url: url)
      request.httpMethod = "POST"
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.setValue(authToken, forHTTPHeaderField: authTokenHeader)

      // Only an add may take minutes.
      request.timeoutInterval = 5

      let body: [String: Any] = ["action": "get", "hash": hash]
      request.httpBody = try? JSONSerialization.data(withJSONObject: body)
      
      let task = session.dataTask(with: request) { data, response, error in
          if let error = error {
              DispatchQueue.main.async {
                  result(FlutterError(code: "STATUS_ERROR", message: error.localizedDescription, details: nil))
              }
              return
          }
          
          if let data = data {
              do {
                   if let jsonObject = try JSONSerialization.jsonObject(with: data, options: []) as? [String: Any] {
                       DispatchQueue.main.async { result(jsonObject) }
                   } else {
                       DispatchQueue.main.async { result(nil) }
                   }
              } catch {
                   DispatchQueue.main.async { result(nil) }
              }
          }
      }
      task.resume()
  }
}
