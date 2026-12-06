import SpentryCore
import SwiftUI

/// The transaction sheet: what it was, its category and switches, lending and household, and edit or delete.
struct TransactionScreen: View {
  let id: Int

  @Environment(AppSession.self) private var session
  @State private var detail = DatabaseQuery<TransactionDetail?> { _ in nil }

  // The task sits on a stack that is always there: SwiftUI never starts one on the empty loading state.
  var body: some View {
    VStack(spacing: 0) { content }
      .task(id: id) {
        let id = id
        await detail.observe(session.database) { try getTransactionDetail($0, id) }
      }
  }

  @ViewBuilder
  private var content: some View {
    switch detail.state {
    case .loading:
      EmptyView()
    case .error(let message):
      TransactionMessage(text: "Couldn't load this: \(message)", isError: true)
    case .ready(nil):
      TransactionMessage(text: "This was deleted.")
    case .ready(let transaction?):
      TransactionDetailView(transaction: transaction)
    }
  }
}

private struct TransactionDetailView: View {
  let transaction: TransactionDetail
  @State private var isEditing = false

  var body: some View {
    if isEditing {
      TransactionEditForm(transaction: transaction) { isEditing = false }
    } else {
      TransactionSummary(transaction: transaction) { isEditing = true }
    }
  }
}

private struct TransactionMessage: View {
  let text: String
  var isError = false

  var body: some View {
    Text(text)
      .appFont(size: 15)
      .foregroundStyle(isError ? Colors.destructive : Colors.secondaryLabel)
      .multilineTextAlignment(.center)
      .frame(maxWidth: .infinity)
      .padding(32)
  }
}

extension View {
  /// `styles.sheet` of the transaction sheet.
  func transactionSheetPadding() -> some View {
    padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 12)
  }
}

/// `styles.group`: rounded rows; each row below the first draws its own divider.
struct DetailGroup<Rows: View>: View {
  @ViewBuilder let rows: Rows

  var body: some View {
    VStack(spacing: 0) { rows }
      .padding(.leading, 14)
      .background(Colors.groupedFill, in: RoundedRectangle(cornerRadius: 12))
  }
}

/// `styles.field`, with the divider above it when it isn't the group's first row.
struct DetailField<Content: View>: View {
  var hasDivider = false
  var spacing: CGFloat = 12
  @ViewBuilder let content: Content

  var body: some View {
    VStack(spacing: 0) {
      if hasDivider { Hairline() }
      HStack(spacing: spacing) { content }
        .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
        .padding(.trailing, 14)
    }
  }
}
