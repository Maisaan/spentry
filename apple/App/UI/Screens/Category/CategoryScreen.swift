import SpentryCore
import SwiftUI

/// One category's spending in a month, leaving out lendings and self transfers.
struct CategoryScreen: View {
  private let category: CategoryId
  private let month: Month

  @Environment(AppSession.self) private var session
  @State private var selectedSource: Source?
  @State private var monthTransactions: DatabaseQuery<[StoredTransaction]>

  init(category: CategoryId, month: Month, source: Source?) {
    self.category = category
    self.month = month
    _selectedSource = State(initialValue: source)
    _monthTransactions = State(initialValue: DatabaseQuery { try listTransactions($0, TransactionFilter(month: month)) })
  }

  var body: some View {
    content
      .navigationTitle(categoryById(category).label)
      .navigationBarTitleDisplayMode(.large)
      .task { await monthTransactions.observe(session.database) }
  }

  @ViewBuilder
  private var content: some View {
    switch monthTransactions.state {
    case .loading:
      Color.clear
    case .error(let message):
      ScrollView {
        ScreenMessage("Couldn't load transactions: \(message)", isError: true)
      }
    case .ready(let transactions):
      let today = maldivesToday(nowMs())
      CategoryTransactions(
        category: category,
        monthName: monthTitle(month, today: today),
        today: today,
        monthTransactions: transactions,
        selectedSource: selectedSource
      ) { selectedSource = $0 }
    }
  }
}

private struct CategoryTransactions: View {
  let category: CategoryId
  let monthName: String
  let today: LocalDate
  let monthTransactions: [StoredTransaction]
  let selectedSource: Source?
  let onSourceChange: (Source?) -> Void

  var body: some View {
    let summary = categoryMonth(
      category, monthTransactions: monthTransactions, selectedSource: selectedSource, rates: ConversionSettings.shared.rates
    )
    let count = summary.transactions.count == 1 ? "1 transaction" : "\(summary.transactions.count) transactions"
    let sections = groupByDay(summary.transactions)

    ScrollView {
      LazyVStack(alignment: .leading, spacing: 0) {
        HStack(spacing: 14) {
          CategoryIcon(category: category, size: 44)
          VStack(alignment: .leading, spacing: 2) {
            CurrencyAmountText(currency: homeCurrency, amountMinor: summary.totalMinor)
            Text("\(summary.sharePercent)% of \(monthName) · \(count)")
              .appFont(size: 15)
              .foregroundStyle(Colors.secondaryLabel)
          }
        }
        .padding(.horizontal, 20)
        .padding(.top, 4)
        if summary.sources.count > 1 {
          SourceFilter(sources: summary.sources, selected: summary.source, onChange: onSourceChange)
        }
        if sections.isEmpty {
          ScreenMessage("Nothing here in \(monthName).")
        }
        TransactionDaySections(sections: sections, today: today)
      }
      .padding(.bottom, 24)
    }
  }
}
