import Foundation
import dnssd

// The home network as the phone remote sees it, over the system's own Bonjour
// (lib/features/remote/data/channel_nearby.dart says what the app asks for).
// The macOS app builds this file too. Everything here lives on the main queue.

/// Why the home network can't be searched or told anything, in the channel's
/// words.
enum NearbyFault: String {
  /// The person said no to the local network.
  case denied

  /// Bonjour doesn't run, or doesn't take what it is asked.
  case unavailable
}

/// A device on the home network that says that it can be steered.
struct NearbyHost: Equatable {
  let id: String
  let name: String
  let address: String
  let port: Int
}

/// One question to Bonjour. It is asked until this is let go of.
private final class Question {
  private var service: DNSServiceRef?

  /// Asks through `begin`, which gets the place for the service. The answers
  /// come on the main queue.
  func ask(_ begin: (UnsafeMutablePointer<DNSServiceRef?>) -> DNSServiceErrorType)
    -> DNSServiceErrorType
  {
    let error = begin(&service)
    guard error == kDNSServiceErr_NoError, let service else { return error }
    return DNSServiceSetDispatchQueue(service, .main)
  }

  deinit {
    if let service { DNSServiceRefDeallocate(service) }
  }
}

/// How long a refusal is borne in silence.
///
/// iOS refuses the first question while the person still reads whether the app
/// may use the local network, and it says nowhere what they answered. While they
/// read, the app isn't in front: so only what is refused in front counts, and
/// only when it is refused again and again. Bonjour also hangs up on an app that
/// was away for long, which the next question mends.
private struct Patience {
  /// The time between two questions, in seconds.
  static let pause = 1.0

  private var count = 0
  private var last = -Double.infinity

  /// What to tell the app after `error`, or nil to ask once more in silence.
  mutating func fault(after error: DNSServiceErrorType, isInFront: Bool) -> NearbyFault? {
    let now = ProcessInfo.processInfo.systemUptime
    // A question that is let stand has no other sign than that nothing comes.
    if now - last > 5 * Self.pause { count = 0 }
    last = now
    guard isInFront else {
      count = 0
      return nil
    }
    count += 1
    guard count > 3 else { return nil }
    switch Int(error) {
    case kDNSServiceErr_PolicyDenied, kDNSServiceErr_NotPermitted: return .denied
    default: return .unavailable
    }
  }
}

/// Says on the home network that this device listens on a port, until it is let
/// go of. Dart does the listening.
final class NearbyAnnouncement {
  private let type: String
  private let name: String
  private let record: [UInt8]
  private let port: UInt16
  private let isInFront: () -> Bool
  /// Told once: nil when Bonjour has taken it. After a fault it goes on trying,
  /// for the person may still say yes.
  private var tell: ((NearbyFault?) -> Void)?
  private var question: Question?
  private var patience = Patience()

  /// Nil where a service can't be described so.
  init?(
    type: String, name: String, id: String, port: Int, isInFront: @escaping () -> Bool,
    tell: @escaping (NearbyFault?) -> Void
  ) {
    let entry = Array("id=\(id)".utf8)
    guard let port = UInt16(exactly: port), port > 0, let length = UInt8(exactly: entry.count)
    else { return nil }
    self.type = type
    self.name = Self.short(name)
    self.record = [length] + entry
    self.port = port
    self.isInFront = isInFront
    self.tell = tell
    ask()
  }

  /// Whoever waits for an answer gets one: another announcement, or none, was
  /// asked for in the meantime.
  func end() {
    question = nil
    answer(nil)
  }

  private func answer(_ fault: NearbyFault?) {
    tell?(fault)
    tell = nil
  }

  private func ask() {
    let question = Question()
    self.question = question
    let error = question.ask {
      DNSServiceRegister(
        $0, 0, 0, name.isEmpty ? nil : name, type, "local.", nil, port.bigEndian,
        UInt16(record.count), record,
        { _, _, error, _, _, _, context in
          Unmanaged<NearbyAnnouncement>.fromOpaque(context!).takeUnretainedValue().heard(error)
        }, Unmanaged.passUnretained(self).toOpaque())
    }
    if error != kDNSServiceErr_NoError { heard(error) }
  }

  private func heard(_ error: DNSServiceErrorType) {
    guard error != kDNSServiceErr_NoError else { return answer(nil) }
    if let fault = patience.fault(after: error, isInFront: isInFront()) { answer(fault) }
    DispatchQueue.main.asyncAfter(deadline: .now() + Patience.pause) { [weak self] in
      guard let self, question != nil else { return }
      ask()
    }
  }

  /// `name` in the 63 bytes that Bonjour has for it.
  private static func short(_ name: String) -> String {
    var short = name
    while short.utf8.count > 63 { short.removeLast() }
    return short
  }
}

/// Searches the home network for one type of service, until it is let go of.
final class NearbySearch {
  private let type: String
  private let isInFront: () -> Bool
  private let tell: ([NearbyHost]) -> Void
  private let fail: (NearbyFault) -> Void
  private var question: Question?
  private var patience = Patience()
  private var found: [Service.Key: Service] = [:]
  private var told: [NearbyHost] = []
  private var telling: DispatchWorkItem?

  /// `tell` gets the whole list at each change, and nothing while it is empty
  /// from the start. After `fail` the search is over.
  init(
    type: String, isInFront: @escaping () -> Bool, tell: @escaping ([NearbyHost]) -> Void,
    fail: @escaping (NearbyFault) -> Void
  ) {
    self.type = type
    self.isInFront = isInFront
    self.tell = tell
    self.fail = fail
    ask()
  }

  func end() {
    question = nil
    found = [:]
    telling?.cancel()
  }

  private func ask() {
    let question = Question()
    self.question = question
    let error = question.ask {
      DNSServiceBrowse(
        $0, 0, 0, type, "local.",
        { _, flags, interface, error, name, type, domain, context in
          let search = Unmanaged<NearbySearch>.fromOpaque(context!).takeUnretainedValue()
          guard error == kDNSServiceErr_NoError else { return search.lost(error) }
          guard let name, let type, let domain else { return }
          search.heard(
            Service.Key(
              name: String(cString: name), type: String(cString: type),
              domain: String(cString: domain), interface: interface),
            isThere: flags & UInt32(kDNSServiceFlagsAdd) != 0)
        }, Unmanaged.passUnretained(self).toOpaque())
    }
    if error != kDNSServiceErr_NoError { lost(error) }
  }

  private func heard(_ key: Service.Key, isThere: Bool) {
    if !isThere {
      found[key] = nil
    } else if found[key] == nil {
      found[key] = Service(key) { [weak self] in self?.changed() }
    }
    changed()
  }

  private func lost(_ error: DNSServiceErrorType) {
    if let fault = patience.fault(after: error, isInFront: isInFront()) {
      end()
      return fail(fault)
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + Patience.pause) { [weak self] in
      guard let self, question != nil else { return }
      found = [:]
      telling?.cancel()
      telling = nil
      // What was there is there again in a moment: no empty list before that.
      changed(within: 2)
      ask()
    }
  }

  /// Tells the list a moment later, for one device brings several answers.
  private func changed(within seconds: Double = 0.1) {
    guard telling == nil else { return }
    let telling = DispatchWorkItem { [weak self] in
      guard let self else { return }
      self.telling = nil
      let hosts = hosts()
      guard hosts != told else { return }
      told = hosts
      tell(hosts)
    }
    self.telling = telling
    DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: telling)
  }

  /// Each device once, though it is heard on every network it shares with this
  /// one.
  private func hosts() -> [NearbyHost] {
    Dictionary(grouping: found.values, by: \.key.name)
      .compactMap { name, services in
        services
          .compactMap { service in service.best.map { (service, $0) } }
          .min { ($0.1.rank, $0.0.key.interface) < ($1.1.rank, $1.0.key.interface) }
          .flatMap { service, address in
            service.id.map {
              NearbyHost(id: $0, name: name, address: address.text, port: service.port)
            }
          }
      }
      .sorted { ($0.name, $0.id) < ($1.name, $1.id) }
  }
}

/// A device's service on one of this device's networks: where it is, asked for
/// as long as it is there. A new port or address comes by itself.
private final class Service {
  struct Key: Hashable {
    let name: String
    let type: String
    let domain: String
    let interface: UInt32
  }

  struct Address: Hashable {
    let text: String
    /// The lower, the better.
    let rank: Int
  }

  let key: Key
  private(set) var id: String?
  private(set) var port = 0
  private var computer: String?
  private var addresses: Set<Address> = []
  private var place: Question?
  private var numbers: Question?
  private let changed: () -> Void

  init(_ key: Key, changed: @escaping () -> Void) {
    self.key = key
    self.changed = changed
    askWhere()
  }

  var best: Address? {
    id == nil ? nil : addresses.min { ($0.rank, $0.text) < ($1.rank, $1.text) }
  }

  private func askWhere() {
    let question = Question()
    place = question
    let error = question.ask {
      DNSServiceResolve(
        $0, 0, key.interface, key.name, key.type, key.domain,
        { _, _, _, error, _, computer, port, length, record, context in
          let service = Unmanaged<Service>.fromOpaque(context!).takeUnretainedValue()
          guard error == kDNSServiceErr_NoError, let computer else { return service.again() }
          service.heard(
            computer: String(cString: computer), port: UInt16(bigEndian: port),
            id: Service.id(in: record, length: length))
        }, Unmanaged.passUnretained(self).toOpaque())
    }
    if error != kDNSServiceErr_NoError { again() }
  }

  private func heard(computer: String, port: UInt16, id: String?) {
    self.id = id
    self.port = Int(port)
    if computer != self.computer {
      self.computer = computer
      addresses = []
      askNumbers(of: computer)
    }
    changed()
  }

  private func askNumbers(of computer: String) {
    let question = Question()
    numbers = question
    let error = question.ask {
      DNSServiceGetAddrInfo(
        $0, 0, key.interface,
        DNSServiceProtocol(kDNSServiceProtocol_IPv4 | kDNSServiceProtocol_IPv6), computer,
        { _, flags, _, error, _, address, _, context in
          let service = Unmanaged<Service>.fromOpaque(context!).takeUnretainedValue()
          // One of the two kinds may well be missing.
          if error == kDNSServiceErr_NoSuchRecord { return }
          guard error == kDNSServiceErr_NoError, let address else { return service.again() }
          service.heard(address, isThere: flags & UInt32(kDNSServiceFlagsAdd) != 0)
        }, Unmanaged.passUnretained(self).toOpaque())
    }
    if error != kDNSServiceErr_NoError { again() }
  }

  private func heard(_ address: UnsafePointer<sockaddr>, isThere: Bool) {
    guard let address = Address(address) else { return }
    if isThere { addresses.insert(address) } else { addresses.remove(address) }
    changed()
  }

  /// Asks for everything anew in a moment. Where the search itself is over by
  /// then, this is too.
  private func again() {
    DispatchQueue.main.asyncAfter(deadline: .now() + Patience.pause) { [weak self] in
      self?.computer = nil
      self?.askWhere()
    }
  }

  private static func id(in record: UnsafePointer<UInt8>?, length: UInt16) -> String? {
    var size: UInt8 = 0
    guard let record, let value = TXTRecordGetValuePtr(length, record, "id", &size) else {
      return nil
    }
    let id = String(decoding: UnsafeRawBufferPointer(start: value, count: Int(size)), as: UTF8.self)
    return id.isEmpty ? nil : id
  }
}

extension Service.Address {
  /// IPv4 first, then what reaches furthest. Bonjour names this device's own
  /// services by the loopback as well, which comes last.
  init?(_ address: UnsafePointer<sockaddr>) {
    var text = [CChar](repeating: 0, count: Int(NI_MAXHOST))
    let size =
      Int32(address.pointee.sa_family) == AF_INET
      ? MemoryLayout<sockaddr_in>.size : MemoryLayout<sockaddr_in6>.size
    guard
      getnameinfo(
        address, socklen_t(size), &text, socklen_t(text.count), nil, 0, NI_NUMERICHOST) == 0
    else { return nil }
    self.text = String(cString: text)
    let isOld = Int32(address.pointee.sa_family) == AF_INET
    if self.text.hasPrefix("127.") || self.text == "::1" || self.text.hasPrefix("fe80::1%lo") {
      rank = 4
    } else if self.text.hasPrefix(isOld ? "169.254." : "fe80:") {
      rank = isOld ? 1 : 3
    } else {
      rank = isOld ? 0 : 2
    }
  }
}

#if canImport(Flutter)
  import Flutter
  import UIKit
#elseif canImport(FlutterMacOS)
  import FlutterMacOS
#endif

#if canImport(Flutter) || canImport(FlutterMacOS)
  /// The two channels of the phone remote.
  final class Nearby: NSObject, FlutterStreamHandler {
    private var announcement: NearbyAnnouncement?
    private var search: NearbySearch?

    static func register(with messenger: FlutterBinaryMessenger) {
      let nearby = Nearby()
      FlutterMethodChannel(name: "skystream/nearby", binaryMessenger: messenger)
        .setMethodCallHandler(nearby.handle)
      FlutterEventChannel(name: "skystream/nearby/hosts", binaryMessenger: messenger)
        .setStreamHandler(nearby)
    }

    private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
      switch call.method {
      case "announce":
        withdraw()
        guard let said = call.arguments as? [String: Any],
          let type = said["type"] as? String, let name = said["name"] as? String,
          let id = said["id"] as? String, let port = said["port"] as? Int,
          let announcement = NearbyAnnouncement(
            type: type, name: name, id: id, port: port, isInFront: Self.isInFront,
            tell: { result($0.map(Self.error)) })
        else { return result(Self.error(.unavailable)) }
        self.announcement = announcement
      case "withdraw":
        withdraw()
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    private func withdraw() {
      announcement?.end()
      announcement = nil
    }

    func onListen(withArguments arguments: Any?, eventSink tell: @escaping FlutterEventSink)
      -> FlutterError?
    {
      search?.end()
      guard let type = arguments as? String else { return Self.error(.unavailable) }
      search = NearbySearch(
        type: type, isInFront: Self.isInFront,
        tell: { hosts in
          tell(
            hosts.map {
              ["id": $0.id, "name": $0.name, "address": $0.address, "port": $0.port] as [String: Any]
            })
        },
        fail: { tell(Self.error($0)) })
      return nil
    }

    func onCancel(withArguments arguments: Any?) -> FlutterError? {
      search?.end()
      search = nil
      return nil
    }

    private static func error(_ fault: NearbyFault) -> FlutterError {
      FlutterError(code: fault.rawValue, message: nil, details: nil)
    }

    /// The Mac's question stands beside the app and takes nothing from it.
    private static func isInFront() -> Bool {
      #if os(iOS)
        UIApplication.shared.applicationState == .active
      #else
        true
      #endif
    }
  }
#endif
