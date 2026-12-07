import SpentryCore
import SwiftUI

struct TransactionEditForm: View {
  let transaction: TransactionDetail
  let onDone: () -> Void

  @Environment(AppSession.self) private var session
  @State private var merchant: String
  @State private var amountText: String
  @State private var isSaving = false
  @FocusState private var focusedField: Field?

  private enum Field {
    case merchant, amount
  }

  init(transaction: TransactionDetail, onDone: @escaping () -> Void) {
    self.transaction = transaction
    self.onDone = onDone
    _merchant = State(initialValue: Self.isUnnamedTransfer(transaction) ? "" : transaction.merchant)
    _amountText = State(initialValue: formatAmount(transaction.amountMinor))
  }

  private static func isUnnamedTransfer(_ transaction: TransactionDetail) -> Bool {
    if case .transfer(_, let isNamed) = transaction.kind { !isNamed } else { false }
  }

  private var isUnnamedTransfer: Bool { Self.isUnnamedTransfer(transaction) }
  private var amount: ParsedAmount? { parseAmount(amountText, defaultCurrency: transaction.currency) }
  private var canSave: Bool { (!merchant.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isUnnamedTransfer) && amount != nil && !isSaving }

  private var merchantInSms: String? {
    if case .card(let card) = transaction.kind { card.merchantInSms } else { nil }
  }

  var body: some View {
    VStack(spacing: 0) {
      SheetTopBar(title: "Edit") {
        GlassButton("Cancel", action: onDone)
      } trailing: {
        GlassButton("Save", prominent: true, isDisabled: !canSave, action: save)
      }

      SheetGroup {
        SheetField {
          Text(merchantInSms == nil ? "Paid to" : "Merchant").sheetLabelStyle()
          TextField(
            "",
            text: $merchant,
            prompt: isUnnamedTransfer ? Text(transaction.merchant).foregroundStyle(Colors.secondaryLabel) : nil
          )
          .sheetInputStyle()
          .textInputAutocapitalization(.words)
          .submitLabel(.done)
          .focused($focusedField, equals: .merchant)
          if focusedField == .merchant && !merchant.isEmpty {
            ClearTextButton { merchant = "" }
          }
        }
        SheetField {
          Text("Amount (\(amount?.currency ?? transaction.currency))").sheetLabelStyle()
          TextField("", text: $amountText)
            .sheetInputStyle()
            .keyboardType(.numbersAndPunctuation)
            .submitLabel(.done)
            .focused($focusedField, equals: .amount)
            .onSubmit { if canSave { save() } }
        }
      }

      SheetFootnote(footnote)
    }
    .transactionSheetPadding()
    .onAppear { focusedField = .merchant }
  }

  private var footnote: String {
    let rename = merchantInSms.map {
      "A new name applies to every purchase the bank calls “\($0)”, including future ones. "
    }
    return (rename ?? "") + "To change the currency, type it before the amount, like “USD 20”."
  }

  private func save() {
    guard let amount, !isSaving else { return }
    isSaving = true
    let edit = TransactionEdit(merchant: merchant.trimmingCharacters(in: .whitespacesAndNewlines), currency: amount.currency, amountMinor: amount.amountMinor)
    let id = transaction.id
    Task {
      defer { isSaving = false }
      do {
        try await session.database.run { try editTransaction($0, id, edit) }
        onDone()
      } catch {
        showAlert("Couldn’t save your changes", error.localizedDescription)
      }
    }
  }
}

/// UITextField's `clearButtonMode = .whileEditing`, which SwiftUI's TextField doesn't offer.
private struct ClearTextButton: View {
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Image(systemName: "xmark.circle.fill")
        .foregroundStyle(Colors.tertiaryLabel)
    }
    .buttonStyle(.plain)
    .accessibilityLabel("Clear text")
  }
}
