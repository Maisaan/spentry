import SpentryCore
import SwiftUI

/// One category for every picked transaction. `current` is the category they already share, if they do.
struct ChooseCategoryForManyScreen: View {
  let transactionIds: [Int]
  let current: CategoryId?
  let includesCardPurchases: Bool

  @Environment(AppSession.self) private var session
  @Environment(\.dismiss) private var dismiss
  @State private var isSaving = false

  var body: some View {
    VStack(spacing: 0) {
      Text(transactionIds.count == 1 ? "Category" : "Category for \(transactionIds.count)")
        .appFont(size: 17, weight: .semibold)
        .foregroundStyle(Colors.label)
      if includesCardPurchases {
        Text("Card purchases change for every purchase from their merchant")
          .appFont(size: 13)
          .foregroundStyle(Colors.secondaryLabel)
          .multilineTextAlignment(.center)
          .padding(.top, 4)
      }
      CategoryGrid(selected: current, onPick: choose)
        .padding(.top, 16)
    }
    .frame(maxWidth: .infinity)
    .padding(.horizontal, 16)
    .padding(.top, 22)
    .padding(.bottom, 28)
  }

  private func choose(_ category: CategoryId) {
    if isSaving { return }
    let ids = transactionIds
    submit(isBusy: $isSaving, failureTitle: "Couldn’t change the category") {
      try await session.database.run { try setTransactionsCategory($0, ids, category) }
      dismiss()
    }
  }
}
