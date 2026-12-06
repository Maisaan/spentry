import SpentryCore
import SwiftUI

/// The month's total in MVR plus any currency without a rate; tapping the total shows the household breakdown.
struct MonthSummary: View {
  let overview: TransactionsOverview
  let month: Month
  let source: Source?
  @Binding var isHouseholdBreakdownOpen: Bool
  @Binding var isSpendingBreakdownOpen: Bool

  @Environment(AppServices.self) private var services

  var body: some View {
    let rates = ConversionSettings.shared.rates
    let spending = spendingOf(overview.transactions)
    let summary = summarizeInHomeCurrency(spending, rates: rates)
    VStack(alignment: .leading, spacing: 0) {
      Button {
        isHouseholdBreakdownOpen.toggle()
      } label: {
        totals(summary)
      }
      .buttonStyle(UnstyledButtonStyle())
      .disabled(source != nil)
      .accessibilityValue(isHouseholdBreakdownOpen ? "expanded" : "collapsed")
      if isHouseholdBreakdownOpen && source == nil {
        HouseholdMonthBreakdown(month: month, paidMinor: summary.totalMinor)
      }
      SpendingBreakdown(
        spending: spending,
        rates: rates,
        convertedTotals: summary.convertedTotals,
        month: month,
        source: source,
        isOpen: $isSpendingBreakdownOpen,
        keyValueStore: services.keyValueStore
      )
    }
    .padding(.horizontal, 20)
    .padding(.top, 4)
  }

  private func totals(_ summary: HomeCurrencySummary) -> some View {
    WrappingRow(columnGap: 14) {
      CurrencyAmountText(currency: homeCurrency, amountMinor: summary.totalMinor)
      ForEach(summary.unconvertedTotals, id: \.currency) { total in
        HStack(spacing: 14) {
          TotalDivider()
          CurrencyAmountText(
            currency: total.currency,
            amountMinor: total.amountMinor,
            amountSize: 22,
            amountKerning: -0.3,
            currencySize: 15,
            amountColor: Colors.secondaryLabel
          )
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .contentShape(Rectangle())
  }
}

private struct TotalDivider: View {
  @Environment(\.displayScale) private var displayScale

  var body: some View {
    Colors.separator.frame(width: 2 / displayScale, height: 26)
  }
}

/// A plain `Pressable`: no press feedback, and no dimming when disabled.
struct UnstyledButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
  }
}
