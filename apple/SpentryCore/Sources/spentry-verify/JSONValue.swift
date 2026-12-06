import Foundation

/// A JSON value printed the same way `src/db/golden-dump.verify.ts` prints it, so the two dumps diff cleanly.
/// Only integers: a double in a dump would need JS number formatting to match.
indirect enum JSONValue: Equatable {
  case null
  case bool(Bool)
  case int(Int)
  case string(String)
  case array([JSONValue])
  case object([String: JSONValue])

  static func optional(_ text: String?) -> JSONValue { text.map(JSONValue.string) ?? .null }
  static func optional(_ number: Int?) -> JSONValue { number.map(JSONValue.int) ?? .null }
  static func optional(_ value: JSONValue?) -> JSONValue { value ?? .null }

  func printed() -> String {
    var output = ""
    write(to: &output, indent: "")
    return output + "\n"
  }

  private func write(to output: inout String, indent: String) {
    switch self {
    case .null: output += "null"
    case .bool(let value): output += value ? "true" : "false"
    case .int(let value): output += String(value)
    case .string(let value): output += jsonQuoted(value)
    case .array(let items):
      if items.isEmpty {
        output += "[]"
        return
      }
      let inner = indent + "  "
      output += "[\n"
      for (index, item) in items.enumerated() {
        output += inner
        item.write(to: &output, indent: inner)
        output += index == items.count - 1 ? "\n" : ",\n"
      }
      output += indent + "]"
    case .object(let fields):
      if fields.isEmpty {
        output += "{}"
        return
      }
      let inner = indent + "  "
      let keys = fields.keys.sorted { $0.utf16.lexicographicallyPrecedes($1.utf16) }
      output += "{\n"
      for (index, key) in keys.enumerated() {
        output += inner + jsonQuoted(key) + ": "
        fields[key]!.write(to: &output, indent: inner)
        output += index == keys.count - 1 ? "\n" : ",\n"
      }
      output += indent + "}"
    }
  }
}

/// `JSON.stringify` of a string. Swift strings hold no lone surrogates, so those never need escaping here.
func jsonQuoted(_ text: String) -> String {
  var quoted = "\""
  for scalar in text.unicodeScalars {
    switch scalar {
    case "\"": quoted += "\\\""
    case "\\": quoted += "\\\\"
    case "\u{08}": quoted += "\\b"
    case "\u{0C}": quoted += "\\f"
    case "\n": quoted += "\\n"
    case "\r": quoted += "\\r"
    case "\t": quoted += "\\t"
    case _ where scalar.value < 0x20:
      let hex = String(scalar.value, radix: 16)
      quoted += "\\u" + String(repeating: "0", count: 4 - hex.count) + hex
    default: quoted.unicodeScalars.append(scalar)
    }
  }
  return quoted + "\""
}

/// Builds a JSON object; `omitIfNil` mirrors a TS property that is `undefined`, which `JSON.stringify` leaves out.
struct JSONObject {
  private(set) var fields: [String: JSONValue] = [:]

  subscript(key: String) -> JSONValue? {
    get { fields[key] }
    set { fields[key] = newValue }
  }

  mutating func omitIfNil(_ key: String, _ text: String?) {
    if let text { fields[key] = .string(text) }
  }

  var value: JSONValue { .object(fields) }
}

extension Dictionary where Key == String, Value == Int {
  var json: JSONValue { .object(mapValues(JSONValue.int)) }
}
