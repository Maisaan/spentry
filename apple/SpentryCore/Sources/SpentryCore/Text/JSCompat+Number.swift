import Foundation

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

/// A positive finite double as the shortest decimal that reads back as it (what JS and ICU start from):
/// value = 0.d₁d₂…dₖ × 10^pointPosition. Zero has no digits.
struct ShortestDecimal: Equatable {
  var digits: [UInt8]
  var pointPosition: Int
}

func shortestDecimal(_ magnitude: Double) -> ShortestDecimal {
  // Swift's description is the shortest round-tripping digits, picking the closest when several are as short.
  let text = magnitude.description
  let parts = text.split(separator: "e", maxSplits: 1)
  let exponent = parts.count == 2 ? Int(parts[1])! : 0
  let mantissa = parts[0]
  let integerPart = mantissa.prefix { $0 != "." }
  var digits = mantissa.compactMap { $0.wholeNumberValue.map(UInt8.init) }
  var pointPosition = integerPart.count + exponent
  while let first = digits.first, first == 0 {
    digits.removeFirst()
    pointPosition -= 1
  }
  while let last = digits.last, last == 0 { digits.removeLast() }
  return ShortestDecimal(digits: digits, pointPosition: digits.isEmpty ? 0 : pointPosition)
}

/// `new Intl.NumberFormat('en', { minimumFractionDigits: n, maximumFractionDigits: n }).format(value)`:
/// half-expand rounding of the shortest decimal, comma grouping, and a minus sign for any negative value, -0 included.
func formatLikeIntl(_ value: Double, fractionDigits: Int) -> String {
  let decimal = shortestDecimal(abs(value))
  let keptCount = decimal.pointPosition + fractionDigits
  var scaled: [UInt8] = []
  if keptCount > 0 {
    scaled = Array(decimal.digits.prefix(keptCount))
    scaled += Array(repeating: 0, count: max(0, keptCount - decimal.digits.count))
  }
  let firstDroppedIndex = max(keptCount, 0)
  let roundsUp = keptCount >= 0 && firstDroppedIndex < decimal.digits.count && decimal.digits[firstDroppedIndex] >= 5
  if roundsUp { scaled = incremented(scaled) }
  if scaled.count < fractionDigits + 1 {
    scaled = Array(repeating: 0, count: fractionDigits + 1 - scaled.count) + scaled
  }
  let integerDigits = scaled.dropLast(fractionDigits).map(String.init).joined()
  let fractionText = scaled.suffix(fractionDigits).map(String.init).joined()
  let sign = value.sign == .minus ? "-" : ""
  return sign + grouped(integerDigits) + (fractionDigits > 0 ? "." + fractionText : "")
}

private func incremented(_ digits: [UInt8]) -> [UInt8] {
  var result = digits
  var index = result.count - 1
  while index >= 0 {
    if result[index] < 9 {
      result[index] += 1
      return result
    }
    result[index] = 0
    index -= 1
  }
  return [1] + result
}

private func grouped(_ integerDigits: String) -> String {
  var groups: [Substring] = []
  var end = integerDigits.endIndex
  while end > integerDigits.startIndex {
    let start = integerDigits.index(end, offsetBy: -3, limitedBy: integerDigits.startIndex) ?? integerDigits.startIndex
    groups.insert(integerDigits[start..<end], at: 0)
    end = start
  }
  return groups.joined(separator: ",")
}

/// `String(number)` (`Number.prototype.toString()`) for a finite number.
public func jsNumberString(_ value: Double) -> String {
  if value.isNaN { return "NaN" }
  if value.isInfinite { return value < 0 ? "-Infinity" : "Infinity" }
  if value == 0 { return "0" }
  if value < 0 { return "-" + jsNumberString(-value) }
  let decimal = shortestDecimal(value)
  let digits = decimal.digits.map(String.init).joined()
  let k = decimal.digits.count
  let n = decimal.pointPosition
  if k <= n && n <= 21 { return digits + String(repeating: "0", count: n - k) }
  if 0 < n && n <= 21 {
    return String(digits.prefix(n)) + "." + String(digits.dropFirst(n))
  }
  if -6 < n && n <= 0 { return "0." + String(repeating: "0", count: -n) + digits }
  let exponent = n - 1
  let exponentText = (exponent < 0 ? "-" : "+") + String(abs(exponent))
  if k == 1 { return digits + "e" + exponentText }
  return String(digits.prefix(1)) + "." + String(digits.dropFirst()) + "e" + exponentText
}
