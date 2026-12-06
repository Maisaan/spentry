import Foundation

/// Characters JS `String.prototype.trim` removes: WhiteSpace (incl. U+FEFF and Zs) and LineTerminator. Not U+0085.
private func isJSWhitespace(_ scalar: Unicode.Scalar) -> Bool {
  switch scalar.value {
  case 0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x20, 0xA0, 0x1680, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000, 0xFEFF: true
  case 0x2000...0x200A: true
  default: false
  }
}

extension String {
  /// `String.prototype.trim()`.
  public var jsTrimmed: String {
    let scalars = unicodeScalars
    guard let start = scalars.firstIndex(where: { !isJSWhitespace($0) }) else { return "" }
    let end = scalars.lastIndex(where: { !isJSWhitespace($0) })!
    return String(scalars[start...end])
  }

  /// `String.prototype.padStart(length, fill)` with a one-character fill.
  func jsPadStart(_ length: Int, _ fill: Character) -> String {
    String(repeating: fill, count: max(0, length - utf16.count)) + self
  }
}

/// JS's default `sort()` order: UTF-16 code units, not Swift's Unicode-aware `<`.
func jsStringPrecedes(_ a: String, _ b: String) -> Bool {
  a.utf16.lexicographicallyPrecedes(b.utf16)
}

/// The order JS enumerates an object's keys in when they were inserted sorted, as every split's are:
/// array-index keys numerically first, then the rest.
public func jsObjectKeyOrder(_ keys: some Sequence<String>) -> [String] {
  let arrayIndex = { (key: String) -> UInt32? in
    guard let index = UInt32(key), index != .max, String(index) == key else { return nil }
    return index
  }
  return keys.sorted { a, b in
    switch (arrayIndex(a), arrayIndex(b)) {
    case let (indexA?, indexB?): indexA < indexB
    case (.some, nil): true
    case (nil, .some): false
    case (nil, nil): jsStringPrecedes(a, b)
    }
  }
}

/// `String.prototype.localeCompare` with the default `en` locale: both go through ICU's collator.
func localeCompare(_ a: String, _ b: String) -> Int {
  switch a.compare(b, locale: Locale(identifier: "en")) {
  case .orderedAscending: -1
  case .orderedSame: 0
  case .orderedDescending: 1
  }
}

/// `Math.round`: halves round towards +∞, and a negative value that rounds to zero gives -0 (Intl prints it as "-0").
public func jsRound(_ value: Double) -> Double {
  guard value.isFinite else { return value }
  let floor = value.rounded(.down)
  let rounded = value - floor >= 0.5 ? floor + 1 : floor
  return rounded == 0 && value < 0 ? -0.0 : rounded
}

/// `Number.MAX_SAFE_INTEGER`.
let maxSafeInteger: Int64 = 9_007_199_254_740_991

/// The value as an `Int` when `Number.isSafeInteger` holds for it.
func jsSafeInteger(_ value: Double) -> Int? {
  guard value.isFinite, value == value.rounded(.towardZero), abs(value) <= Double(maxSafeInteger) else { return nil }
  return Int(value)
}

/// `Number(string)` for decimal text: blank is 0, anything unparsable is NaN.
func jsNumber(_ text: String) -> Double {
  let trimmed = text.jsTrimmed
  if trimmed.isEmpty { return 0 }
  guard trimmed.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == "." || $0 == "-" || $0 == "+" || $0 == "e" || $0 == "E") }) else { return .nan }
  return Double(trimmed) ?? .nan
}

// MARK: - JSON

/// A parsed JSON value that JS would see as `typeof value === 'number'`.
func jsonNumber(_ value: Any) -> Double? {
  guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
  return number.doubleValue
}

/// `Number.isInteger` for a parsed JSON value, as an `Int`.
func jsonInteger(_ value: Any) -> Int? {
  guard let number = jsonNumber(value), number == number.rounded(.towardZero) else { return nil }
  return Int(exactly: number)
}

/// `JSON.stringify` of a string: only quotes, backslashes and control characters escaped.
/// Swift strings hold no lone surrogates, so those never need escaping here.
public func jsonStringLiteral(_ text: String) -> String {
  var literal = "\""
  for scalar in text.unicodeScalars {
    switch scalar {
    case "\"": literal += "\\\""
    case "\\": literal += "\\\\"
    case "\u{08}": literal += "\\b"
    case "\u{0C}": literal += "\\f"
    case "\n": literal += "\\n"
    case "\r": literal += "\\r"
    case "\t": literal += "\\t"
    case _ where scalar.value < 0x20: literal += "\\u" + String(scalar.value, radix: 16).jsPadStart(4, "0")
    default: literal.unicodeScalars.append(scalar)
    }
  }
  return literal + "\""
}

/// `JSON.stringify` of an array of strings.
func jsonStringArray(_ strings: [String]) -> String {
  "[" + strings.map(jsonStringLiteral).joined(separator: ",") + "]"
}

/// `JSON.stringify` of an object whose fields are already JSON text, in the given key order.
func jsonObject(_ fields: [(String, String)]) -> String {
  "{" + fields.map { key, json in jsonStringLiteral(key) + ":" + json }.joined(separator: ",") + "}"
}
