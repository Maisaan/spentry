import SpentryCore
import SwiftUI

struct ChooseCategoryScreen: View {
  let transactionId: Int

  @Environment(AppSession.self) private var session
  @State private var transaction = DatabaseQuery<TransactionDetail?> { _ in nil }

  // The task sits on a stack that is always there: SwiftUI never starts one on the empty loading state.
  var body: some View {
    VStack(spacing: 0) { content }
      .task(id: transactionId) {
        let id = transactionId
        await transaction.observe(session.database) { try getTransactionDetail($0, id) }
      }
  }

  @ViewBuilder
  private var content: some View {
    switch transaction.state {
    case .loading: EmptyView()
    case .error(let message): ScreenMessage(message)
    case .ready(nil): ScreenMessage("This was deleted.")
    case .ready(let detail?): CategoryPicker(transaction: detail)
    }
  }
}

private struct CategoryPicker: View {
  let transaction: TransactionDetail

  @Environment(AppSession.self) private var session
  @Environment(\.dismiss) private var dismiss
  @State private var isSaving = false

  var body: some View {
    VStack(spacing: 0) {
      Text("Category")
        .appFont(size: 17, weight: .semibold)
        .foregroundStyle(Colors.label)
      if case .card = transaction.kind {
        Text("Applies to every purchase from \(transaction.merchant)")
          .appFont(size: 13)
          .foregroundStyle(Colors.secondaryLabel)
          .multilineTextAlignment(.center)
          .padding(.top, 4)
      }
      CategoryGrid(selected: transaction.category, onPick: choose)
        .padding(.top, 16)
    }
    .frame(maxWidth: .infinity)
    .padding(.horizontal, 16)
    .padding(.top, 22)
    .padding(.bottom, 28)
  }

  private func choose(_ category: CategoryId) {
    if isSaving { return }
    isSaving = true
    let id = transaction.id
    Task {
      defer { isSaving = false }
      do {
        try await session.database.run { try setTransactionCategory($0, id, category) }
        dismiss()
      } catch {
        showAlert("Couldn’t change the category", error.localizedDescription)
      }
    }
  }
}
