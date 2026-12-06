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

  /// `String.prototype.length`: UTF-16 code units.
  public var jsLength: Int { utf16.count }
}

/// `Math.round`: halves round towards +∞, and a negative value that rounds to zero gives -0 (Intl prints it as "-0").
public func jsRound(_ value: Double) -> Double {
  guard value.isFinite else { return value }
  let floor = value.rounded(.down)
  let rounded = value - floor >= 0.5 ? floor + 1 : floor
  return rounded == 0 && value < 0 ? -0.0 : rounded
}

/// `Number.MAX_SAFE_INTEGER`.
public let maxSafeInteger: Int64 = 9_007_199_254_740_991

/// `Number(string)` for decimal text: blank is 0, anything unparsable is NaN.
public func jsNumber(_ text: String) -> Double {
  let trimmed = text.jsTrimmed
  if trimmed.isEmpty { return 0 }
  guard trimmed.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == "." || $0 == "-" || $0 == "+" || $0 == "e" || $0 == "E") }) else { return .nan }
  return Double(trimmed) ?? .nan
}
