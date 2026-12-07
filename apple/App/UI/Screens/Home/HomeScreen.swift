import PhotosUI
import SpentryCore
import SwiftUI

/// The month's spending, or a search across every month.
struct HomeScreen: View {
  @Environment(AppSession.self) private var session
  @Environment(Router.self) private var router
  @Environment(AppLock.self) private var appLock
  @Environment(HouseholdController.self) private var household

  @State private var month: Month
  @State private var source: Source?
  @State private var search = ""
  @State private var overview: DatabaseQuery<LoadedOverview>
  // Held here, outside the lazy list, which can drop the state of a header scrolled far out of view.
  @State private var isHouseholdBreakdownOpen = false
  @State private var isSpendingBreakdownOpen: Bool
  @State private var selection = TransactionSelection()
  @State private var isPickingSlip = false
  @State private var pickedSlip: PhotosPickerItem?

  init(settings: SettingsStore) {
    let request = OverviewRequest(month: monthOf(maldivesToday(nowMs())), source: nil, search: nil)
    _month = State(initialValue: request.month)
    _overview = State(initialValue: DatabaseQuery { try loadOverview($0, request) })
    _isSpendingBreakdownOpen = State(initialValue: isSpendingBreakdownSavedOpen(settings))
  }

  private var isSearching: Bool { !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

  // The household breakdown closes whenever the month summary goes away, so it's closed when the summary returns.
  private var isMonthSummaryShown: Bool {
    if case .ready(let loaded) = overview.state { loaded.search == nil } else { false }
  }

  // The filter travels with its rows, so labels never describe a month or search the rows aren't from yet.
  private var request: OverviewRequest {
    OverviewRequest(month: month, source: source, search: isSearching ? search.trimmingCharacters(in: .whitespacesAndNewlines) : nil)
  }

  var body: some View {
    let today = maldivesToday(nowMs())
    let title = monthTitle(overview.value?.month ?? month, today: today)
    content(today: today)
      .navigationTitle(title)
      .navigationBarTitleDisplayMode(.large)
      .toolbar {
        if selection.isActive {
          ToolbarItem(placement: .topBarLeading) { endPickingButton }
          ToolbarItem(placement: .topBarTrailing) { pickAllButton }
        } else {
          ToolbarItemGroup(placement: .topBarLeading) {
            moreMenu
            addMenu
          }
          ToolbarItemGroup(placement: .topBarTrailing) {
            if !isSearching {
              monthButtons(currentMonth: monthOf(today))
            }
          }
        }
        ToolbarSpacer(.flexible, placement: .bottomBar)
        DefaultToolbarItem(kind: .search, placement: .bottomBar)
      }
      .toolbarVisibility(selection.isActive ? .hidden : .automatic, for: .bottomBar)
      .searchable(text: $search, prompt: "Search transactions")
      .searchToolbarBehavior(.minimize)
      .environment(\.transactionSelection, selection)
      .safeAreaInset(edge: .bottom) {
        if selection.isActive, let loaded = overview.value {
          SelectionBar(picked: loaded.overview.transactions.filter { selection.contains($0.id) }, selection: selection)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
      }
      .sensoryFeedback(.impact(weight: .medium), trigger: selection.isActive) { _, isActive in isActive }
      .task(id: request) { [request] in
        await overview.observe(session.database) { try loadOverview($0, request) }
      }
      // Picks belong to the rows they were made on, so another month, source or search starts afresh.
      .onChange(of: request) { endPicking() }
      .onChange(of: household.inviteArrivals, initial: true) {
        if household.invite != nil { router.present(.householdJoin) }
      }
      .onChange(of: isMonthSummaryShown) { _, isShown in
        if !isShown { isHouseholdBreakdownOpen = false }
      }
      .photosPicker(isPresented: $isPickingSlip, selection: $pickedSlip, matching: .images)
      .onChange(of: pickedSlip) { _, item in
        guard let item else { return }
        pickedSlip = nil
        Task { await reviewPickedSlip(item, session: session, router: router, appLock: appLock) }
      }
  }

  @ViewBuilder
  private func content(today: LocalDate) -> some View {
    switch overview.state {
    case .loading:
      Color.clear
    case .error(let message):
      ScrollView {
        ScreenMessage("Couldn't load transactions: \(message)", isError: true)
      }
    case .ready(let loaded):
      HomeTransactionList(
        loaded: loaded,
        today: today,
        isHouseholdBreakdownOpen: $isHouseholdBreakdownOpen,
        isSpendingBreakdownOpen: $isSpendingBreakdownOpen
      ) { source = $0 }
    }
  }

  private var endPickingButton: some View {
    Button(action: endPicking) { Image(systemName: "xmark") }
      .accessibilityLabel("Done selecting")
  }

  @ViewBuilder
  private var pickAllButton: some View {
    let ids = overview.value?.overview.transactions.map(\.id) ?? []
    let isAllPicked = !ids.isEmpty && selection.containsAll(ids)
    Button(isAllPicked ? "Deselect all" : "Select all") {
      if isAllPicked { selection.deselect(ids) } else { selection.select(ids) }
    }
  }

  private func endPicking() {
    withAnimation(.smooth(duration: 0.3)) { selection.end() }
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
      Button { isPickingSlip = true } label: {
        Label { Text("Slip from Photos") } icon: { Image(ToolbarIcon.galleryImport) }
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
