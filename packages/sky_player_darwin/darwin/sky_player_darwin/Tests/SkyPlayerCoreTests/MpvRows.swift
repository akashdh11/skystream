@testable import SkyPlayerCore

// mpv's `track-list` as a test writes it.

extension MpvValue {
  static func tracks(_ rows: MpvValue...) -> MpvValue { .list(rows) }

  static func row(
    _ type: String, _ id: Double, selected: Bool = false, _ fields: [String: MpvValue] = [:]
  ) -> MpvValue {
    var all = fields
    (all["type"], all["id"], all["selected"]) = (.text(type), .number(id), .flag(selected))
    if selected, all["main-selection"] == nil { all["main-selection"] = 0 }
    return .map(all)
  }
}

extension MpvValue: ExpressibleByStringLiteral, ExpressibleByBooleanLiteral, ExpressibleByIntegerLiteral,
  ExpressibleByFloatLiteral, ExpressibleByDictionaryLiteral
{
  public init(stringLiteral value: String) { self = .text(value) }
  public init(booleanLiteral value: Bool) { self = .flag(value) }
  public init(integerLiteral value: Int) { self = .number(Double(value)) }
  public init(floatLiteral value: Double) { self = .number(value) }
  public init(dictionaryLiteral elements: (String, MpvValue)...) { self = .map(Dictionary(elements) { $1 }) }
}
