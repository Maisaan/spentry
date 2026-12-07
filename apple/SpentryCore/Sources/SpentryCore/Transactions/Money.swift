import Foundation

public let homeCurrency = "MVR"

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

private let amountFormat = FloatingPointFormatStyle<Double>.number
  .rounded(rule: .toNearestOrAwayFromZero).locale(Locale(identifier: "en_US"))

public func formatAmount(_ amountMinor: Int) -> String {
  (Double(amountMinor) / 100).formatted(amountFormat.precision(.fractionLength(2)))
}

/// `1234.00`: no grouping, for a field the amount will be typed over.
public func editableAmountText(_ amountMinor: Int) -> String {
  let sign = amountMinor < 0 ? "-" : ""
  let magnitude = amountMinor.magnitude
  let cents = magnitude % 100
  return "\(sign)\(magnitude / 100).\(cents < 10 ? "0" : "")\(cents)"
}

/// To the nearest whole unit, for compact summaries.
public func formatRoundedAmount(_ amountMinor: Int) -> String {
  let units = (Double(amountMinor) / 100).roundedHalfUp()
  let sign = units == 0 && amountMinor < 0 ? "-" : ""
  return sign + units.formatted(amountFormat.precision(.fractionLength(0)))
}

/// Home-currency amounts go unlabelled; every other currency is named.
public func formatMoney(_ total: some CurrencyAmount) -> String {
  total.currency == homeCurrency ? formatAmount(total.amountMinor) : "\(total.currency) \(formatAmount(total.amountMinor))"
}

func totalsByCurrency(_ transactions: [some CurrencyAmount]) -> [CurrencyTotal] {
  var totals: [CurrencyTotal] = []
  for transaction in transactions {
    if let index = totals.firstIndex(where: { $0.currency == transaction.currency }) {
      totals[index].amountMinor += transaction.amountMinor
    } else {
      totals.append(CurrencyTotal(currency: transaction.currency, amountMinor: transaction.amountMinor))
    }
  }
  return totals.sorted { homeCurrencyFirst($0.currency, $1.currency) }
}

/// Home-currency units per one unit of each foreign currency.
public typealias ConversionRates = [String: Double]

let noConversionRates: ConversionRates = [:]

func toHomeCurrency(_ total: some CurrencyAmount, rates: ConversionRates) -> Int? {
  if total.currency == homeCurrency { return total.amountMinor }
  guard let rate = rates[total.currency] else { return nil }
  // An absurd rate leaves the total unconverted rather than overflowing.
  return Int(exactly: (Double(total.amountMinor) * rate).roundedHalfUp())
}

/// Spending in the home currency plus every foreign currency that has a conversion rate.
public func homeCurrencyTotal(_ transactions: [some CurrencyAmount], rates: ConversionRates) -> Int {
  summarizeInHomeCurrency(transactions, rates: rates).totalMinor
}

public struct ConvertedTotal: CurrencyAmount, Equatable, Hashable, Sendable {
  public var currency: String
  public var amountMinor: Int
  public var homeAmountMinor: Int
}

public struct HomeCurrencySummary: Equatable, Sendable {
  public var totalMinor: Int
  public var convertedTotals: [ConvertedTotal]
  public var unconvertedTotals: [CurrencyTotal]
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

/// A saved rate as it was typed: `15.42`, `15`.
public func formatConversionRate(_ rate: Double) -> String {
  rate.formatted(.number.grouping(.never).precision(.fractionLength(0...20)).locale(Locale(identifier: "en_US_POSIX")))
}

/// `1,234.5` → 123450: digits with optional thousands commas and at most two decimals, as a count of hundredths.
func hundredths(_ text: some StringProtocol) -> Int? {
  let parts = String(text).filter { $0 != "," }.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
  guard (1...2).contains(parts.count), parts.allSatisfy({ $0.allSatisfy { ("0"..."9").contains($0) } }) else { return nil }
  let fraction = parts.count == 2 ? parts[1] : ""
  guard fraction.count <= 2, let whole = Int(parts[0]), let fractionValue = Int(fraction.padding(toLength: 2, withPad: "0", startingAt: 0))
  else { return nil }
  let (scaledWhole, overflowed) = whole.multipliedReportingOverflow(by: 100)
  return overflowed ? nil : scaledWhole + fractionValue
}

public func parseConversionRate(_ text: String) -> Double? {
  let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
  guard trimmed.wholeMatch(of: /[0-9]+(?:\.[0-9]+)?/) != nil, let rate = Double(trimmed) else { return nil }
  return rate > 0 ? rate : nil
}

private func homeCurrencyFirst(_ a: String, _ b: String) -> Bool {
  if a == homeCurrency { return b != homeCurrency }
  if b == homeCurrency { return false }
  return a.compare(b, locale: Locale(identifier: "en")) == .orderedAscending
}
