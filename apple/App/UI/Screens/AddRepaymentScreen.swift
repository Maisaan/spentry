import SpentryCore
import SwiftUI

struct AddRepaymentScreen: View {
  let lendingId: Int

  @Environment(AppSession.self) private var session
  @State private var detail: DatabaseQuery<TransactionDetail?>

  init(lendingId: Int) {
    self.lendingId = lendingId
    _detail = State(initialValue: DatabaseQuery { try getTransactionDetail($0, lendingId) })
  }

  // The task sits on a stack that is always there: SwiftUI never starts one on the empty loading state.
  var body: some View {
    VStack(spacing: 0) { content }
      .task { await detail.observe(session.database) }
  }

  @ViewBuilder
  private var content: some View {
    switch detail.state {
    case .loading:
      EmptyView()
    case .error(let message):
      SheetMessage(message)
    case .ready(let detail):
      if let transaction = detail?.transaction, let lending = transaction.lending {
        RepaymentForm(transaction: transaction, lending: lending)
      } else {
        SheetMessage("This is no longer marked as lent.")
      }
    }
  }
}

private struct RepaymentForm: View {
  let transaction: StoredTransaction
  let lending: Lending

  @Environment(AppSession.self) private var session
  @Environment(Router.self) private var router
  @State private var amountText: String
  @State private var repaidAt = Date()
  @State private var isSaving = false

  init(transaction: StoredTransaction, lending: Lending) {
    self.transaction = transaction
    self.lending = lending
    _amountText = State(initialValue: formatAmount(lending.owedMinor))
  }

  private var amount: ParsedAmount? { parseAmount(amountText, defaultCurrency: transaction.currency) }
  private var isTooMuch: Bool { amount.map { $0.amountMinor > lending.owedMinor } ?? false }
  private var canSave: Bool { amount != nil && !isTooMuch && !isSaving }

  var body: some View {
    VStack(spacing: 0) {
      SheetTopBar(title: "Repayment") {
        GlassButton("Cancel") { router.back() }
      } trailing: {
        GlassButton("Add", prominent: true, isDisabled: !canSave, action: save)
      }
      SheetGroup {
        SheetField {
          Text("From").sheetLabelStyle()
          Text(transaction.merchant).sheetValueStyle().lineLimit(1)
        }
        SheetField {
          Text("Amount (\(transaction.currency))").sheetLabelStyle()
          FormTextField(text: $amountText, placeholder: "0.00", autoFocus: true, selectsAllOnFocus: true)
            .keyboardType(.decimalPad)
            .sheetInputStyle()
        }
        SheetField {
          Text("When").sheetLabelStyle()
          DatePicker("When", selection: $repaidAt, in: repaidRange, displayedComponents: [.date, .hourAndMinute])
            .labelsHidden()
            .frame(maxWidth: .infinity, minHeight: 46, alignment: .trailing)
        }
      }
      SheetFootnote(
        "\(formatMoney(CurrencyTotal(currency: transaction.currency, amountMinor: lending.owedMinor))) still owed. A repayment can’t be more than that.",
        isError: isTooMuch
      )
    }
    .sheetPadding()
  }

  /// From the lent transaction until now; a transaction stamped later than this phone's clock still leaves a valid range.
  private var repaidRange: ClosedRange<Date> {
    let now = Date()
    let lentAt = parseInstant(transaction.occurredAt).map { date(fromEpochMs: $0) } ?? now
    return min(lentAt, now)...now
  }

  private func save() {
    guard canSave, let amount else { return }
    isSaving = true
    let entry = RepaymentEntry(amountMinor: amount.amountMinor, repaidAt: epochMs(repaidAt))
    let lendingId = transaction.id
    Task {
      defer { isSaving = false }
      do {
        try await session.database.run { try addRepayment($0, lendingId, entry) }
        router.back()
      } catch {
        showAlert("Couldn’t add the repayment", describeError(error))
      }
    }
  }
}
