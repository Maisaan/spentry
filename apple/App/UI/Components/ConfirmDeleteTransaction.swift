import SpentryCore
import UIKit

/// The confirmation's wording, which depends on what the delete takes with it.
struct DeleteTransactionConfirmation: Equatable {
  let noun: String
  let title: String
  let message: String

  init(_ transaction: StoredTransaction) {
    if case .transfer = transaction.kind { noun = "transfer" } else { noun = "purchase" }
    let hasRepayments = (transaction.lending?.repaidMinor ?? 0) != 0
    let alsoDeleted: String? =
      if transaction.hasSms && hasRepayments {
        "Its SMS and repayments are"
      } else if transaction.hasSms {
        "Its SMS is"
      } else if hasRepayments {
        "Its repayments are"
      } else {
        nil
      }
    title = "Delete this \(noun)?"
    message = "\(alsoDeleted.map { "\($0) deleted too. " } ?? "")This can’t be undone."
  }
}

/// Asks before deleting a transaction, then deletes it; a failure is shown in its own alert.
@MainActor
func confirmDeleteTransaction(
  _ database: Database,
  _ transaction: StoredTransaction,
  onDeleted: (@MainActor () -> Void)? = nil,
  onCancel: (@MainActor () -> Void)? = nil
) {
  let confirmation = DeleteTransactionConfirmation(transaction)
  let transactionId = transaction.id
  showAlert(confirmation.title, confirmation.message, buttons: [
    AlertButton(title: "Cancel", style: .cancel, action: onCancel),
    AlertButton(title: "Delete", style: .destructive) {
      Task {
        do {
          try await database.run { try deleteTransaction($0, transactionId) }
          onDeleted?()
        } catch {
          showAlert("Couldn’t delete the \(confirmation.noun)", describeError(error))
        }
      }
    },
  ])
}
