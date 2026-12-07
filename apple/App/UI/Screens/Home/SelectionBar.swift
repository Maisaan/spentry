import SpentryCore
import SwiftUI
import UIKit

private let barHeight: CGFloat = 64
private let openAnimation = Animation.smooth(duration: 0.45)

/// While picking rows: what they add up to, opening into a breakdown, beside a menu of actions for all of them.
struct SelectionBar: View {
  let picked: [StoredTransaction]
  let selection: TransactionSelection

  @State private var isOpen = false

  var body: some View {
    let summary = summarizeSelection(picked, rates: ConversionSettings.shared.rates)
    GlassEffectContainer(spacing: 10) {
      HStack(alignment: .bottom, spacing: 10) {
        SelectionSummaryPanel(summary: summary, isOpen: $isOpen)
        SelectionActionsMenu(picked: picked, summary: summary, selection: selection)
          .padding(.bottom, (barHeight - SelectionActionsMenu.size) / 2)
          // Menu has no opened callback and claims the tap, so the breakdown closes on touch-down instead.
          .simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { _ in closeBreakdown() })
      }
    }
    .padding(.horizontal, 16)
    .padding(.bottom, 4)
    // Picking another row means the reader is back in the list, so the breakdown gets out of the way.
    .onChange(of: selection.ids, closeBreakdown)
  }

  private func closeBreakdown() {
    if isOpen { withAnimation(openAnimation) { isOpen = false } }
  }
}

private struct SelectionSummaryPanel: View {
  let summary: SelectionSummary
  @Binding var isOpen: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      if isOpen {
        SelectionBreakdown(summary: summary)
          .transition(BreakdownRevealTransition())
      }
      header
    }
    // A stronger fill than the detail sheet's, so the share bars behind each category stay distinct.
    .environment(\.cardFill, Colors.secondaryFill)
    .glassEffect(.regular, in: .rect(cornerRadius: barHeight / 2))
  }

  private var header: some View {
    Button {
      withAnimation(openAnimation) { isOpen.toggle() }
    } label: {
      VStack(alignment: .leading, spacing: 8) {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
          Text("\(summary.count) selected")
            .appFont(size: 13, weight: .semibold)
            .foregroundStyle(Colors.secondaryLabel)
          Spacer(minLength: 0)
          CurrencyAmountText(
            currency: homeCurrency,
            amountMinor: summary.total.totalMinor,
            amountSize: 19,
            amountKerning: -0.3,
            currencySize: 13
          )
          Chevron(direction: isOpen ? .down : .up, size: 13)
        }
        if !isOpen && !summary.groupTotals.isEmpty {
          SpendingBar(totals: summary.groupTotals)
            .transition(.opacity)
        }
      }
      .padding(.horizontal, 22)
      .frame(minHeight: barHeight)
      .contentShape(Rectangle())
    }
    .buttonStyle(UnstyledButtonStyle())
    .accessibilityLabel("\(summary.count) selected, \(homeCurrency) \(formatAmount(summary.total.totalMinor))")
    .accessibilityHint(isOpen ? "Hides the breakdown" : "Shows the breakdown")
  }
}

private let breakdownMaxHeight: CGFloat = 460

private struct SelectionBreakdown: View {
  let summary: SelectionSummary

  @State private var contentHeight: CGFloat = 0

  // A scroll view fills all the height it's offered, so it's held to its content's height, up to a cap for long lists.
  var body: some View {
    ScrollView {
      content.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
    }
    .scrollBounceBehavior(.basedOnSize)
    .scrollIndicators(.hidden)
    .frame(height: min(contentHeight, breakdownMaxHeight))
  }

  private var content: some View {
    VStack(alignment: .leading, spacing: 12) {
      let converted = summary.total.convertedTotals
      if converted.contains(where: { $0.currency != homeCurrency }) {
        BreakdownGroup {
          ForEach(Array(converted.enumerated()), id: \.element.currency) { index, total in
            CurrencyRow(total: total, hasDivider: index > 0)
          }
        }
      }
      if !summary.groupTotals.isEmpty {
        GroupRows(totals: summary.groupTotals)
      }
      ForEach(notes, id: \.self) { note in
        Text(note)
          .appFont(size: 13)
          .foregroundStyle(Colors.secondaryLabel)
          .padding(.horizontal, 14)
      }
    }
    .padding(.horizontal, 8)
    .padding(.top, 8)
  }

  private var notes: [String] {
    var notes: [String] = []
    if summary.selfTransferCount > 0 {
      let amounts = summary.selfTransferTotals.map { "\($0.currency) \(formatAmount($0.amountMinor))" }.joined(separator: " · ")
      let noun = summary.selfTransferCount == 1 ? "self transfer" : "self transfers"
      notes.append("\(summary.selfTransferCount) \(noun) (\(amounts)) left out of the total.")
    }
    if !summary.total.unconvertedTotals.isEmpty {
      let amounts = summary.total.unconvertedTotals.map { "\($0.currency) \(formatAmount($0.amountMinor))" }.joined(separator: " · ")
      notes.append("\(amounts) left out: no conversion rate set.")
    }
    return notes
  }
}

private struct SelectionActionsMenu: View {
  static let size: CGFloat = 48

  let picked: [StoredTransaction]
  let summary: SelectionSummary
  let selection: TransactionSelection

  @Environment(AppSession.self) private var session
  @Environment(Router.self) private var router
  @State private var isInHousehold = DatabaseQuery<Bool> { _ in false }

  var body: some View {
    Menu {
      Button(action: changeCategory) {
        Label { Text("Change category") } icon: { Image(IconsaxIconName.category) }
      }
      if isInHousehold.value ?? false {
        Button { setVisibility(true) } label: {
          Label { Text("Show to household") } icon: { Image(ToolbarIcon.home) }
        }
        Button { setVisibility(false) } label: {
          Label("Keep private", systemImage: "eye.slash")
        }
      }
      Divider()
      Button(action: copyTotal) {
        Label { Text("Copy total") } icon: { Image(IconsaxSymbol.documentCopy) }
        Text(totalText)
      }
      Divider()
      Button(role: .destructive, action: confirmDelete) {
        Label { Text("Delete") } icon: { Image(ToolbarIcon.trash) }
      }
    } label: {
      Image(ToolbarIcon.more)
        .foregroundStyle(Colors.label)
        .frame(width: Self.size, height: Self.size)
        .contentShape(Circle())
    }
    .menuOrder(.fixed)
    .disabled(picked.isEmpty)
    .glassEffect(.regular.interactive(), in: .circle)
    .accessibilityLabel("Actions for selected")
    .task {
      await isInHousehold.observe(session.database) { try getHousehold($0) != nil }
    }
  }

  private var totalText: String {
    "\(homeCurrency) \(formatAmount(summary.total.totalMinor))"
  }

  private func changeCategory() {
    let categories = Set(picked.map(\.category))
    router.present(.chooseCategoryForMany(
      transactionIds: picked.map(\.id),
      current: categories.count == 1 ? categories.first : nil,
      includesCardPurchases: picked.contains { if case .card = $0.kind { true } else { false } }
    ))
  }

  // Self transfers never reach the household, so they're left as they are.
  private func setVisibility(_ isVisible: Bool) {
    let ids = picked.filter { !$0.isSelfTransfer }.map(\.id)
    startWrite(session.database, failureTitle: "Couldn’t change them") { try setHouseholdVisibility($0, ids, isVisible) }
  }

  private func copyTotal() {
    UIPasteboard.general.string = totalText
  }

  private func confirmDelete() {
    let ids = picked.map(\.id)
    let database = session.database
    let selection = selection
    showAlert(
      "Delete \(transactionCount(ids.count))?",
      "Any SMS and repayments they have are deleted too. This can’t be undone.",
      buttons: [
        AlertButton(title: "Cancel", style: .cancel),
        AlertButton(title: "Delete", style: .destructive) {
          Task {
            do {
              try await database.run { try deleteTransactions($0, ids) }
              selection.end()
            } catch {
              showAlert("Couldn’t delete them", error.localizedDescription)
            }
          }
        },
      ]
    )
  }
}

private func transactionCount(_ count: Int) -> String {
  count == 1 ? "1 transaction" : "\(count) transactions"
}
