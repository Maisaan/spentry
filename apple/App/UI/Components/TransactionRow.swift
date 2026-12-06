import SpentryCore
import SwiftUI

/// A transaction in a list: opens its detail sheet on tap; swipe left, or the VoiceOver Delete action, asks to delete it.
/// `detail` replaces the usual source and time line.
struct TransactionRow: View {
  let transaction: StoredTransaction
  var detail: String?

  @Environment(Router.self) private var router
  @Environment(AppSession.self) private var session

  var body: some View {
    SwipeToDeleteRow { close in
      confirmDeleteTransaction(session.database, transaction, onCancel: close)
    } content: {
      Button {
        router.present(.transaction(id: transaction.id))
      } label: {
        rowContent
      }
      .buttonStyle(PressHighlightButtonStyle(normal: Colors.background, pressed: Colors.groupedFill))
      .accessibilityLabel(accessibilityText)
      .accessibilityAction(named: "Delete") {
        confirmDeleteTransaction(session.database, transaction)
      }
    }
  }

  private var rowContent: some View {
    HStack(spacing: 12) {
      CategoryIcon(category: transaction.category)
      VStack(alignment: .leading, spacing: 1) {
        Text(transaction.merchant)
          .appFont(size: 16, weight: .medium)
          .foregroundStyle(Colors.label)
          .lineLimit(1)
        metaText(meta)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      VStack(alignment: .trailing, spacing: 1) {
        Text(formatMoney(transaction))
          .appFont(size: 16, weight: .medium)
          .monospacedDigit()
          .foregroundStyle(transaction.isSelfTransfer ? Colors.secondaryLabel : Colors.label)
        if transaction.isSelfTransfer, let status {
          metaText(status)
        }
        if let lending = transaction.lending, let lendingStatus {
          metaText(lendingStatus, color: lending.owedMinor > 0 ? Colors.warning : Colors.success)
        }
      }
    }
    .padding(.horizontal, 20)
    .frame(height: 60)
  }

  private func metaText(_ text: String, color: Color = Colors.secondaryLabel) -> some View {
    Text(text)
      .appFont(size: 13)
      .foregroundStyle(color)
  }

  private var meta: String {
    if let detail { return detail }
    let source = if case .transfer(let bank, _) = transaction.kind { "\(bank.rawValue) transfer" } else { sourceOf(transaction).rawValue }
    let time = transaction.occurredAt.dropFirst(11).prefix(5)
    return "\(source) · \(time)"
  }

  private var lendingStatus: String? {
    transaction.lending.map { $0.owedMinor > 0 ? "\(formatAmount($0.owedMinor)) owed" : "Repaid" }
  }

  private var status: String? {
    transaction.isSelfTransfer ? "Self transfer" : lendingStatus
  }

  private var accessibilityText: String {
    [transaction.merchant, formatMoney(transaction), meta, status]
      .compactMap { $0 }
      .filter { !$0.isEmpty }
      .joined(separator: ", ")
  }
}
