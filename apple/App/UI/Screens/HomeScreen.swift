import SpentryCore
import SwiftUI

/// The month's spending, or a search across every month. `index.tsx`.
struct HomeScreen: View {
  @Environment(AppSession.self) private var session
  @Environment(Router.self) private var router
  @Environment(AppLock.self) private var appLock
  @Environment(HouseholdController.self) private var household
  @Environment(AppServices.self) private var services

  @State private var month: Month
  @State private var source: Source?
  @State private var search = ""
  @State private var overview: DatabaseQuery<LoadedOverview>
  // Held here, outside the lazy list, which can drop the state of a header scrolled far out of view.
  @State private var isHouseholdBreakdownOpen = false
  @State private var savedSpendingBreakdownOpen: Bool?

  init() {
    let request = OverviewRequest(month: monthOf(maldivesToday(nowMs())), source: nil, search: nil)
    _month = State(initialValue: request.month)
    _overview = State(initialValue: DatabaseQuery { try loadOverview($0, request) })
  }

  private var isSearching: Bool { !search.jsTrimmed.isEmpty }

  // Expo remounted the summary whenever it came back, closing the household breakdown.
  private var isMonthSummaryShown: Bool {
    if case .ready(let loaded) = overview.state { loaded.search == nil } else { false }
  }

  private var isSpendingBreakdownOpen: Binding<Bool> {
    Binding(get: { savedSpendingBreakdownOpen ?? false }, set: { savedSpendingBreakdownOpen = $0 })
  }

  // The filter travels with its rows, so labels never describe a month or search the rows aren't from yet.
  private var request: OverviewRequest {
    OverviewRequest(month: month, source: source, search: isSearching ? search.jsTrimmed : nil)
  }

  var body: some View {
    let today = maldivesToday(nowMs())
    let title = monthTitle(overview.value?.month ?? month, today: today)
    content(today: today)
      .navigationTitle(title)
      .backButtonTitle(title)
      .navigationBarTitleDisplayMode(.large)
      .toolbar {
        ToolbarItemGroup(placement: .topBarLeading) {
          moreMenu
          addMenu
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
          if !isSearching {
            monthButtons(currentMonth: monthOf(today))
          }
        }
        DefaultToolbarItem(kind: .search, placement: .bottomBar)
      }
      .searchable(text: $search, prompt: "Search transactions")
      .task(id: request) { [request] in
        await overview.observe(session.database) { try loadOverview($0, request) }
      }
      .onChange(of: household.inviteArrivals, initial: true) {
        if household.invite != nil { router.present(.householdJoin) }
      }
      .onChange(of: isMonthSummaryShown) { _, isShown in
        if !isShown { isHouseholdBreakdownOpen = false }
      }
      .onAppear {
        if savedSpendingBreakdownOpen == nil {
          savedSpendingBreakdownOpen = isSpendingBreakdownSavedOpen(services.keyValueStore)
        }
      }
  }

  @ViewBuilder
  private func content(today: LocalDate) -> some View {
    switch overview.state {
    case .loading:
      Color.clear
    case .error(let message):
      ScrollView {
        ListMessage(text: "Couldn't load transactions: \(message)", color: Colors.destructive)
      }
    case .ready(let loaded):
      HomeTransactionList(
        loaded: loaded,
        today: today,
        isHouseholdBreakdownOpen: $isHouseholdBreakdownOpen,
        isSpendingBreakdownOpen: isSpendingBreakdownOpen
      ) { source = $0 }
    }
  }

  private var moreMenu: some View {
    Menu {
      Button { router.push(.lending) } label: { Label { Text("Lending") } icon: { Image(ToolbarIcon.moneySend) } }
      Button { router.push(.household) } label: { Label { Text("Household") } icon: { Image(ToolbarIcon.home) } }
      Button { router.push(.settings) } label: { Label { Text("Settings") } icon: { Image(ToolbarIcon.setting) } }
    } label: {
      Image(ToolbarIcon.more)
    }
    .accessibilityLabel("More")
  }

  private var addMenu: some View {
    Menu {
      Button { router.present(.add(slip: nil)) } label: {
        Label { Text("Add cash spending") } icon: { Image(ToolbarIcon.edit) }
      }
      Button {
        Task { await pasteBankRecord(session: session, router: router, appLock: appLock) }
      } label: {
        Label { Text("Paste SMS or slip") } icon: { Image(ToolbarIcon.clipboardImport) }
      }
    } label: {
      Image(ToolbarIcon.add)
    }
    .accessibilityLabel("Add")
  }

  @ViewBuilder
  private func monthButtons(currentMonth: Month) -> some View {
    Button { month = shiftMonth(month, -1) } label: { Image(ToolbarIcon.arrowLeft) }
      .accessibilityLabel("Previous month")
      .disabled(overview.value.map { !$0.overview.hasEarlierTransactions } ?? false)
    Button { month = shiftMonth(month, 1) } label: { Image(ToolbarIcon.arrowRight) }
      .accessibilityLabel("Next month")
      .disabled(month >= currentMonth)
  }
}

struct OverviewRequest: Hashable, Sendable {
  var month: Month
  var source: Source?
  var search: String?
}

struct LoadedOverview: Sendable {
  var month: Month
  var source: Source?
  var search: String?
  var overview: TransactionsOverview
}

private func loadOverview(_ db: SQLiteConnection, _ request: OverviewRequest) throws -> LoadedOverview {
  let filter = request.search.map { TransactionFilter(source: request.source, search: $0) }
    ?? TransactionFilter(month: request.month, source: request.source)
  return LoadedOverview(
    month: request.month, source: request.source, search: request.search, overview: try loadTransactionsOverview(db, filter)
  )
}
