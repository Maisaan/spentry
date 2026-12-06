import Foundation

public let homeCurrency = "MVR"

/// What `Pick<StoredTransaction, 'currency' | 'amountMinor'>` gives the TS money helpers.
public protocol CurrencyAmount {
  var currency: String { get }
  var amountMinor: Int { get }
}

public struct CurrencyTotal: CurrencyAmount, Equatable, Hashable, Sendable {
  public var currency: String
  public var amountMinor: Int

  public init(currency: String, amountMinor: Int) {
    self.currency = currency
    self.amountMinor = amountMinor
  }
}

extension StoredTransaction: CurrencyAmount {}

public func formatAmount(_ amountMinor: Int) -> String {
  formatLikeIntl(Double(amountMinor) / 100, fractionDigits: 2)
}

/// To the nearest whole unit, for compact summaries.
public func formatRoundedAmount(_ amountMinor: Int) -> String {
  formatLikeIntl(jsRound(Double(amountMinor) / 100), fractionDigits: 0)
}

/// Home-currency amounts go unlabelled; every other currency is named.
public func formatMoney(_ total: some CurrencyAmount) -> String {
  total.currency == homeCurrency ? formatAmount(total.amountMinor) : "\(total.currency) \(formatAmount(total.amountMinor))"
}

public func totalsByCurrency(_ transactions: [some CurrencyAmount]) -> [CurrencyTotal] {
  var currencies: [String] = []
  var totals: [String: Int] = [:]
  for transaction in transactions {
    if totals[transaction.currency] == nil { currencies.append(transaction.currency) }
    totals[transaction.currency, default: 0] += transaction.amountMinor
  }
  return currencies
    .map { CurrencyTotal(currency: $0, amountMinor: totals[$0]!) }
    .sorted { homeCurrencyFirst($0.currency, $1.currency) < 0 }
}

/// Home-currency units per one unit of each foreign currency.
public typealias ConversionRates = [String: Double]

public let noConversionRates: ConversionRates = [:]

public func toHomeCurrency(_ total: some CurrencyAmount, rates: ConversionRates) -> Int? {
  if total.currency == homeCurrency { return total.amountMinor }
  guard let rate = rates[total.currency] else { return nil }
  let converted = jsRound(Double(total.amountMinor) * rate)
  // JS keeps going with Infinity or numbers past 2^53; an Int can't hold them, so an absurd rate leaves the total unconverted.
  guard converted.isFinite, abs(converted) <= Double(maxSafeInteger) else { return nil }
  return Int(converted)
}

/// Spending in the home currency plus every foreign currency that has a conversion rate.
public func homeCurrencyTotal(_ transactions: [some CurrencyAmount], rates: ConversionRates) -> Int {
  summarizeInHomeCurrency(transactions, rates: rates).totalMinor
}

public struct ConvertedTotal: CurrencyAmount, Equatable, Hashable, Sendable {
  public var currency: String
  public var amountMinor: Int
  public var homeAmountMinor: Int

  public init(currency: String, amountMinor: Int, homeAmountMinor: Int) {
    self.currency = currency
    self.amountMinor = amountMinor
    self.homeAmountMinor = homeAmountMinor
  }
}

public struct HomeCurrencySummary: Equatable, Sendable {
  public var totalMinor: Int
  public var convertedTotals: [ConvertedTotal]
  public var unconvertedTotals: [CurrencyTotal]

  public init(totalMinor: Int, convertedTotals: [ConvertedTotal], unconvertedTotals: [CurrencyTotal]) {
    self.totalMinor = totalMinor
    self.convertedTotals = convertedTotals
    self.unconvertedTotals = unconvertedTotals
  }
}

public func summarizeInHomeCurrency(_ transactions: [some CurrencyAmount], rates: ConversionRates) -> HomeCurrencySummary {
  var convertedTotals: [ConvertedTotal] = []
  var unconvertedTotals: [CurrencyTotal] = []
  for total in totalsByCurrency(transactions) {
    if let homeAmountMinor = toHomeCurrency(total, rates: rates) {
      convertedTotals.append(ConvertedTotal(currency: total.currency, amountMinor: total.amountMinor, homeAmountMinor: homeAmountMinor))
    } else {
      unconvertedTotals.append(total)
    }
  }
  return HomeCurrencySummary(
    totalMinor: convertedTotals.reduce(0) { $0 + $1.homeAmountMinor },
    convertedTotals: convertedTotals,
    unconvertedTotals: unconvertedTotals
  )
}

private let conversionRatePattern = try! NSRegularExpression(pattern: #"^[0-9]+(\.[0-9]+)?\z"#)

public func parseConversionRate(_ text: String) -> Double? {
  let trimmed = text.jsTrimmed
  guard conversionRatePattern.matches(trimmed), let rate = Double(trimmed) else { return nil }
  return rate > 0 ? rate : nil
}

private func homeCurrencyFirst(_ a: String, _ b: String) -> Int {
  if a == homeCurrency { return -1 }
  if b == homeCurrency { return 1 }
  return localeCompare(a, b)
}

/// `String.prototype.localeCompare` with the default `en` locale: both go through ICU's collator.
func localeCompare(_ a: String, _ b: String) -> Int {
  switch a.compare(b, locale: Locale(identifier: "en")) {
  case .orderedAscending: -1
  case .orderedSame: 0
  case .orderedDescending: 1
  }
}

// MARK: - JS number formatting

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
