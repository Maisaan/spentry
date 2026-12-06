import SpentryCore
import SwiftUI

struct HomeTransactionList: View {
  let loaded: LoadedOverview
  let today: LocalDate
  @Binding var isHouseholdBreakdownOpen: Bool
  @Binding var isSpendingBreakdownOpen: Bool
  let onSourceChange: (Source?) -> Void

  @Environment(InboxDrainer.self) private var inboxDrainer

  private var overview: TransactionsOverview { loaded.overview }

  var body: some View {
    let sections = groupByDay(overview.transactions)
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
        header
        if sections.isEmpty {
          HomeEmptyState(
            message: emptyMessage(monthName: monthTitle(loaded.month, today: today)),
            hasAnyTransactions: overview.hasAnyTransactions
          )
        }
        TransactionDaySections(sections: sections, today: today)
      }
      .padding(.bottom, 24)
    }
    .scrollIndicators(.hidden)
  }

  @ViewBuilder
  private var header: some View {
    if let problem = inboxDrainer.problem {
      Text(problem)
        .appFont(size: 15)
        .foregroundStyle(Colors.destructive)
        .padding(.horizontal, 20)
        .padding(.top, 12)
    }
    if loaded.search == nil {
      MonthSummary(
        overview: overview,
        month: loaded.month,
        source: loaded.source,
        isHouseholdBreakdownOpen: $isHouseholdBreakdownOpen,
        isSpendingBreakdownOpen: $isSpendingBreakdownOpen
      )
    }
    if overview.sources.count > 1 {
      SourceFilter(sources: overview.sources, selected: loaded.source, onChange: onSourceChange)
    }
    if overview.owedLending.count > 0 {
      OwedLendingBanner(owedLending: overview.owedLending)
    }
    if overview.possibleTransferCount + overview.missedPurchaseCount + overview.unreadableSmsCount > 0 {
      ReviewBanner(
        possibleTransferCount: overview.possibleTransferCount,
        missedPurchaseCount: overview.missedPurchaseCount,
        unreadableSmsCount: overview.unreadableSmsCount
      )
    }
  }

  private func emptyMessage(monthName: String) -> String {
    if let search = loaded.search { return "Nothing matches “\(search)”." }
    if !overview.hasAnyTransactions { return "No transactions yet. They appear once Shortcuts passes your bank texts to Spentry." }
    if let source = loaded.source { return "Nothing from \(source.rawValue) in \(monthName)." }
    return "Nothing spent in \(monthName)."
  }
}

private struct HomeEmptyState: View {
  let message: String
  let hasAnyTransactions: Bool

  @Environment(Router.self) private var router

  var body: some View {
    VStack(spacing: 4) {
      ListMessage(text: message)
      if !hasAnyTransactions {
        Button("Set up SMS logging") { router.push(.setup) }
          .buttonStyle(PressDimButtonStyle())
          .appFont(size: 17, weight: .semibold)
          .foregroundStyle(Colors.tint)
          .padding(.bottom, 32)
      }
    }
    .frame(maxWidth: .infinity)
  }
}
