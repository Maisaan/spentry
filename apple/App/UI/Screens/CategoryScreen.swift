import SpentryCore
import SwiftUI

/// One category's spending in a month, leaving out lendings and self transfers. `category/[id].tsx`.
struct CategoryScreen: View {
  private let category: CategoryId
  private let month: Month

  @Environment(AppSession.self) private var session
  @State private var sourceName: String?
  @State private var monthTransactions: DatabaseQuery<[StoredTransaction]>

  init(id: String, month: String?, source: String?) {
    category = CategoryId(rawValue: id) ?? .other
    let month = month.flatMap { $0.wholeMatch(of: /[0-9]{4}-[0-9]{2}/) != nil ? $0 : nil } ?? monthOf(maldivesToday(nowMs()))
    self.month = month
    _sourceName = State(initialValue: source.flatMap { $0.isEmpty ? nil : $0 })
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
        ListMessage(text: "Couldn't load transactions: \(message)", color: Colors.destructive)
      }
    case .ready(let transactions):
      let today = maldivesToday(nowMs())
      CategoryTransactions(
        category: category,
        monthName: monthTitle(month, today: today),
        today: today,
        monthTransactions: transactions,
        sourceName: sourceName
      ) { sourceName = $0?.rawValue }
    }
  }
}

private struct CategoryTransactions: View {
  let category: CategoryId
  let monthName: String
  let today: LocalDate
  let monthTransactions: [StoredTransaction]
  let sourceName: String?
  let onSourceChange: (Source?) -> Void

  var body: some View {
    let rates = ConversionSettings.shared.rates
    let inCategory = monthTransactions.filter { $0.category == category && $0.lending == nil && !$0.isSelfTransfer }
    let sources = uniqueSources(inCategory).sorted { cashLast($0, $1) < 0 }
    let source = sources.first { $0.rawValue == sourceName }
    let fromSource = { (transaction: StoredTransaction) in source == nil || sourceOf(transaction) == source }
    let shown = inCategory.filter(fromSource)
    let categoryTotal = homeCurrencyTotal(shown, rates: rates)
    let monthTotal = homeCurrencyTotal(spendingOf(monthTransactions.filter(fromSource)), rates: rates)
    let share = monthTotal > 0 ? Int(jsRound(Double(categoryTotal) / Double(monthTotal) * 100)) : 0
    let count = shown.count == 1 ? "1 transaction" : "\(shown.count) transactions"
    let sections = groupByDay(shown)

    ScrollView {
      LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
        HStack(spacing: 14) {
          CategoryIcon(category: category, size: 44)
          VStack(alignment: .leading, spacing: 2) {
            CurrencyAmountText(currency: homeCurrency, amountMinor: categoryTotal)
            Text("\(share)% of \(monthName) · \(count)")
              .appFont(size: 15)
              .foregroundStyle(Colors.secondaryLabel)
          }
        }
        .padding(.horizontal, 20)
        .padding(.top, 4)
        if sources.count > 1 {
          SourceFilter(sources: sources, selected: source, onChange: onSourceChange)
        }
        if sections.isEmpty {
          ListMessage(text: "Nothing here in \(monthName).")
        }
        TransactionDaySections(sections: sections, today: today)
      }
      .padding(.bottom, 24)
    }
  }
}

private func uniqueSources(_ transactions: [StoredTransaction]) -> [Source] {
  var seen: Set<Source> = []
  return transactions.map(sourceOf).filter { seen.insert($0).inserted }
}

private func cashLast(_ a: Source, _ b: Source) -> Int {
  if a == .Cash || b == .Cash { return a == .Cash ? 1 : -1 }
  switch a.rawValue.compare(b.rawValue, locale: Locale(identifier: "en")) {
  case .orderedAscending: return -1
  case .orderedSame: return 0
  case .orderedDescending: return 1
  }
}
