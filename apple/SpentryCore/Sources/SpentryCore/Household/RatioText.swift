import Foundation

/// Basis points as a percentage, dropping trailing zeros: 5000 → "50", 3333 → "33.33".
public func formatPercent(_ basisPoints: Int) -> String {
  jsNumberString(jsNumber(jsToFixed((Double(basisPoints) / Double(fullRatio)) * 100, fractionDigits: 2)))
}

private let percentText = try! NSRegularExpression(pattern: #"^[0-9]{1,3}(\.[0-9]{1,2})?\z"#)

/// A typed percentage as basis points, or nil unless it's 0–100 with at most two decimals.
public func parsePercent(_ text: String) -> Int? {
  var trimmed = text.jsTrimmed
  if trimmed.hasSuffix("%") { trimmed.removeLast() }
  guard percentText.matches(trimmed) else { return nil }
  let basisPoints = Int(jsRound(jsNumber(trimmed) * 100))
  return basisPoints <= fullRatio ? basisPoints : nil
}

public func describeRatio(members: [HouseholdMember], ratio: Ratio) -> String {
  let active = members.filter(\.isActive)
  if active.count < 2 { return "Equal" }
  return active.map { formatPercent(ratio[$0.memberId] ?? 0) }.joined(separator: " / ")
}

public func describeRatio(_ household: Household) -> String {
  describeRatio(members: household.members, ratio: household.ratio)
}

/// `Number.prototype.toFixed` for a finite value below 1e21: the exact binary value rounded half up, not its shortest decimal.
func jsToFixed(_ value: Double, fractionDigits: Int) -> String {
  let sign = value < 0 ? "-" : ""
  let magnitude = abs(value)
  var scale: UInt128 = 1
  for _ in 0..<fractionDigits { scale *= 10 }
  // magnitude = significand × 2^exponent exactly, with an integer significand.
  let significand = UInt128(magnitude.significandBitPattern | (magnitude.isNormal ? 1 << 52 : 0))
  let exponent = (magnitude.isNormal ? Int(magnitude.exponent) : -1022) - 52
  let scaled: UInt128
  if exponent >= 0 {
    scaled = significand * scale << exponent
  } else if -exponent >= 120 {
    scaled = 0
  } else {
    let shift = -exponent
    let numerator = significand * scale
    let quotient = numerator >> shift
    let remainder = numerator - (quotient << shift)
    scaled = quotient + (remainder << 1 >= UInt128(1) << shift ? 1 : 0)
  }
  var digits = String(scaled)
  if digits.count <= fractionDigits { digits = String(repeating: "0", count: fractionDigits + 1 - digits.count) + digits }
  guard fractionDigits > 0 else { return sign + digits }
  return sign + digits.dropLast(fractionDigits) + "." + digits.suffix(fractionDigits)
}
