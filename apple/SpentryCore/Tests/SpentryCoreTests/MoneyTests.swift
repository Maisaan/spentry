import Foundation
import Testing
@testable import SpentryCore

private let usdAt15_42: ConversionRates = ["USD": 15.42]

@Suite("money") struct MoneyTests {
  @Test("totals each currency separately, home currency first")
  func totalsEachCurrencySeparately() {
    let totals = totalsByCurrency([
      CurrencyTotal(currency: "USD", amountMinor: 1799),
      CurrencyTotal(currency: "MVR", amountMinor: 30000),
      CurrencyTotal(currency: "EUR", amountMinor: 500),
      CurrencyTotal(currency: "MVR", amountMinor: 136700),
    ])
    #expect(totals == [
      CurrencyTotal(currency: "MVR", amountMinor: 166700),
      CurrencyTotal(currency: "EUR", amountMinor: 500),
      CurrencyTotal(currency: "USD", amountMinor: 1799),
    ])
  }

  @Test("labels only foreign currencies")
  func labelsOnlyForeignCurrencies() {
    #expect(formatMoney(CurrencyTotal(currency: "MVR", amountMinor: 147601)) == "1,476.01")
    #expect(formatMoney(CurrencyTotal(currency: "USD", amountMinor: 1799)) == "USD 17.99")
  }

  @Test("adds up home-currency spending only when no rates are set")
  func addsUpHomeCurrencyOnly() {
    #expect(
      homeCurrencyTotal(
        [
          CurrencyTotal(currency: "MVR", amountMinor: 30000),
          CurrencyTotal(currency: "USD", amountMinor: 1799),
          CurrencyTotal(currency: "MVR", amountMinor: 4200),
        ],
        rates: noConversionRates
      ) == 34200
    )
  }

  @Test("converts foreign currencies that have a rate into the home-currency total")
  func convertsForeignCurrencies() {
    let summary = summarizeInHomeCurrency(
      [
        CurrencyTotal(currency: "MVR", amountMinor: 30000),
        CurrencyTotal(currency: "USD", amountMinor: 1000),
        CurrencyTotal(currency: "USD", amountMinor: 799),
        CurrencyTotal(currency: "EUR", amountMinor: 500),
      ],
      rates: usdAt15_42
    )
    #expect(summary == HomeCurrencySummary(
      totalMinor: 30000 + 27741,
      convertedTotals: [
        ConvertedTotal(currency: "MVR", amountMinor: 30000, homeAmountMinor: 30000),
        ConvertedTotal(currency: "USD", amountMinor: 1799, homeAmountMinor: 27741),
      ],
      unconvertedTotals: [CurrencyTotal(currency: "EUR", amountMinor: 500)]
    ))
  }

  @Test("reads a positive conversion rate and rejects anything else")
  func readsAPositiveConversionRate() {
    #expect(parseConversionRate(" 15.42 ") == 15.42)
    #expect(parseConversionRate("15") == 15)
    #expect(parseConversionRate("") == nil)
    #expect(parseConversionRate("0") == nil)
    #expect(parseConversionRate("15.") == nil)
    #expect(parseConversionRate("-1") == nil)
    #expect(parseConversionRate("1,000") == nil)
  }

  @Test("converts at the rate, rounding halves up", arguments: [(1, 3), (-1, -2), (3, 8), (-3, -7)])
  func convertsRoundingHalvesUp(amountMinor: Int, homeAmountMinor: Int) {
    #expect(toHomeCurrency(CurrencyTotal(currency: "USD", amountMinor: amountMinor), rates: ["USD": 2.5]) == homeAmountMinor)
  }

  @Test("shows a saved rate as it was typed", arguments: [
    (15.42, "15.42"), (15, "15"), (0.5, "0.5"), (15.123456789, "15.123456789"), (100, "100"), (0.0001, "0.0001"),
    (1234567.891, "1234567.891"), (0.30000000000000004, "0.30000000000000004"),
  ])
  func showsASavedRate(rate: Double, text: String) {
    #expect(formatConversionRate(rate) == text)
  }
}

@Suite struct NumberFormattingTests {
  @Test(arguments: [
    (0, "0.00", "0"), (1, "0.01", "0"), (-1, "-0.01", "-0"), (5, "0.05", "0"), (99, "0.99", "1"), (100, "1.00", "1"),
    (-147601, "-1,476.01", "-1,476"), (147601, "1,476.01", "1,476"), (100000, "1,000.00", "1,000"),
    (99999999, "999,999.99", "1,000,000"), (123456789012, "1,234,567,890.12", "1,234,567,890"),
    (900719925474099, "9,007,199,254,740.99", "9,007,199,254,741"),
    (9007199254740991, "90,071,992,547,409.90", "90,071,992,547,410"),
    (-9007199254740991, "-90,071,992,547,409.90", "-90,071,992,547,410"),
    (-50, "-0.50", "-0"), (-49, "-0.49", "-0"), (-51, "-0.51", "-1"), (50, "0.50", "1"), (149, "1.49", "1"),
    (150, "1.50", "2"), (-150, "-1.50", "-1"), (-250, "-2.50", "-2"), (250, "2.50", "3"),
  ])
  func formatsAmounts(amountMinor: Int, amount: String, rounded: String) {
    #expect(formatAmount(amountMinor) == amount)
    #expect(formatRoundedAmount(amountMinor) == rounded)
  }

  @Test func roundsHalvesUp() {
    #expect(0.49999999999999994.roundedHalfUp() == 0)
    #expect(2.5.roundedHalfUp() == 3)
    #expect((-2.5).roundedHalfUp() == -2)
    #expect(4503599627370497.0.roundedHalfUp() == 4503599627370497)
  }

  @Test func leavesATotalUnconvertedWhenTheRateIsTooLargeForAnAmount() {
    #expect(toHomeCurrency(CurrencyTotal(currency: "USD", amountMinor: 1000), rates: ["USD": 1e300]) == nil)
    #expect(toHomeCurrency(CurrencyTotal(currency: "USD", amountMinor: 0), rates: ["USD": .infinity]) == nil)
  }

  @Test func sortsForeignCurrenciesAlphabeticallyWithLowercaseFirst() {
    let totals = totalsByCurrency(["USD", "usd", "EUR", "eur", "MVR", "AB", "ABC", "Ab", "aB"].map { CurrencyTotal(currency: $0, amountMinor: 1) })
    #expect(totals.map(\.currency) == ["MVR", "aB", "Ab", "AB", "ABC", "eur", "EUR", "usd", "USD"])
  }
}
