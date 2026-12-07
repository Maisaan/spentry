import SpentryCore
import SwiftUI

struct TransactionSummary: View {
  let transaction: TransactionDetail
  let onEdit: () -> Void

  @Environment(AppSession.self) private var session
  @Environment(Router.self) private var router
  @Environment(\.dismiss) private var dismiss

  private var isTransfer: Bool {
    if case .transfer = transaction.kind { true } else { false }
  }

  var body: some View {
    VStack(spacing: 0) {
      HStack {
        Spacer()
        GlassButton("Edit", action: onEdit)
      }
      .frame(minHeight: 32)

      TransactionHero(transaction: transaction)

      DetailGroup {
        ForEach(Array(summaryFields(transaction.transaction).enumerated()), id: \.element.label) { index, field in
          DetailField(hasDivider: index > 0) {
            Text(field.label).appFont(size: 16).foregroundStyle(Colors.secondaryLabel)
            Text(field.value)
              .appFont(size: 16)
              .monospacedDigit()
              .foregroundStyle(Colors.label)
              .multilineTextAlignment(.trailing)
              .frame(maxWidth: .infinity, alignment: .trailing)
              .textSelection(.enabled)
          }
        }
        categoryRow
        if isTransfer { SelfTransferSwitchRow(transaction: transaction) }
        if !transaction.isSelfTransfer { LentSwitchRow(transaction: transaction) }
      }
      TransactionFootnote(transaction: transaction)
      LendingRepayments(transaction: transaction)
      HouseholdSection(transaction: transaction)

      if let slipText = transaction.slipText { OriginalText(title: "Transfer slip", text: slipText) }
      if let smsBody = transaction.smsBody { OriginalText(title: "Original SMS", text: smsBody) }

      GlassButton("Delete \(isTransfer ? "Transfer" : "Purchase")", role: .destructive, fullWidth: true) {
        confirmDeleteTransaction(session.database, transaction.transaction, onDeleted: { dismiss() })
      }
      .padding(.top, 20)
    }
    .transactionSheetPadding()
  }

  private var categoryRow: some View {
    let category = categoryById(transaction.category)
    return Button {
      router.present(.chooseCategory(transactionId: transaction.id))
    } label: {
      DetailField(hasDivider: true) {
        Text("Category").appFont(size: 16).foregroundStyle(Colors.secondaryLabel)
        HStack(spacing: 8) {
          CategoryIcon(category: category.id, size: 26)
          Text(category.label)
            .appFont(size: 16)
            .foregroundStyle(Colors.label)
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        Chevron()
      }
    }
    .buttonStyle(PressHighlightButtonStyle(pressed: .clear))
    .accessibilityLabel("Category, \(category.label)")
  }
}

private struct TransactionHero: View {
  let transaction: TransactionDetail

  var body: some View {
    VStack(spacing: 4) {
      CategoryIcon(category: transaction.category, size: 56)
      Text(transaction.merchant)
        .appFont(size: 20, weight: .semibold)
        .foregroundStyle(Colors.label)
        .multilineTextAlignment(.center)
        .textSelection(.enabled)
        .padding(.top, 8)
      HStack(alignment: .firstTextBaseline, spacing: 0) {
        Text("\(transaction.currency) ")
          .appFont(size: 18, weight: .medium)
          .foregroundStyle(Colors.secondaryLabel)
        Text(formatAmount(transaction.amountMinor))
          .appFont(size: 34, weight: .semibold)
          .tracking(-0.6)
          .monospacedDigit()
          .foregroundStyle(Colors.label)
      }
      .accessibilityElement(children: .combine)
      Text(fullDateTime(transaction.occurredAt))
        .appFont(size: 15)
        .foregroundStyle(Colors.secondaryLabel)
    }
    .frame(maxWidth: .infinity)
    .padding(.top, 2)
    .padding(.bottom, 22)
  }
}

private struct SelfTransferSwitchRow: View {
  let transaction: TransactionDetail
  @Environment(AppSession.self) private var session

  var body: some View {
    SwitchRow(label: "Self transfer", value: transaction.isSelfTransfer, onValueChange: toggle)
  }

  private func toggle(_ isOn: Bool) {
    guard isOn, (transaction.lending?.repaidMinor ?? 0) != 0 else { return setSelfTransfer(isOn) }
    showAlert(
      "Make it a self transfer?",
      "It stops being lent, and its repayments are deleted.",
      buttons: [
        AlertButton(title: "Cancel", style: .cancel),
        AlertButton(title: "Delete Repayments", style: .destructive) { setSelfTransfer(true) },
      ]
    )
  }

  private func setSelfTransfer(_ isOn: Bool) {
    let id = transaction.id
    startWrite(session.database, failureTitle: "Couldn’t change it") { try SpentryCore.setSelfTransfer($0, id, isOn) }
  }
}

private struct TransactionFootnote: View {
  let transaction: TransactionDetail

  var body: some View {
    let notes = footnotes(rates: ConversionSettings.shared.rates)
    if !notes.isEmpty { SheetFootnote(notes.joined(separator: " ")) }
  }

  private func footnotes(rates: ConversionRates) -> [String] {
    var notes: [String] = []
    if case .transfer(let bank, _) = transaction.kind, transaction.slipText == nil {
      notes.append(
        bank == .BML
          ? "BML doesn’t text transfer amounts, so the name and amount are yours."
          : "\(bank.rawValue)’s SMS doesn’t say who you paid. Paste the transfer slip, or edit to add the name."
      )
    }
    if transaction.currency != homeCurrency {
      notes.append(
        rates[transaction.currency] != nil
          ? "Charged in \(transaction.currency). Totals count it in \(homeCurrency) at your rate."
          : "Charged in \(transaction.currency). Not converted to \(homeCurrency)."
      )
    }
    return notes
  }
}

private struct OriginalText: View {
  let title: String
  let text: String
  @State private var isOpen = false

  var body: some View {
    DetailGroup {
      Button {
        isOpen.toggle()
      } label: {
        HStack {
          Text(title).appFont(size: 16).foregroundStyle(Colors.label)
          Spacer(minLength: 0)
          Chevron(direction: isOpen ? .up : .down)
        }
        .frame(minHeight: 46)
        .padding(.trailing, 14)
      }
      .buttonStyle(PressHighlightButtonStyle(pressed: .clear))
      .accessibilityLabel(title)
      .accessibilityValue(isOpen ? "Expanded" : "Collapsed")

      if isOpen {
        Hairline()
        Text(text)
          .font(.custom("Menlo", size: 12.5))
          .lineSpacing(18 - menloLineHeight)
          .foregroundStyle(Colors.label)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.vertical, 12)
          .padding(.trailing, 14)
          .textSelection(.enabled)
      }
    }
    .padding(.top, 16)
  }

  private var menloLineHeight: CGFloat {
    UIFont(name: "Menlo", size: 12.5)?.lineHeight ?? 18
  }
}

private struct SummaryField {
  let label: String
  let value: String
}

private func summaryFields(_ transaction: StoredTransaction) -> [SummaryField] {
  switch transaction.kind {
  case .cash:
    return [SummaryField(label: "Paid with", value: "Cash")]
  case .transfer(let bank, _):
    return [SummaryField(label: "From", value: "\(bank.rawValue) account")]
  case .card(let card):
    let bank = card.bank.rawValue
    let cardName = card.cardLast4.flatMap { $0.isEmpty ? nil : "\(bank) ••\($0)" } ?? "\(bank) card"
    var fields = [SummaryField(label: "Card", value: cardName)]
    if let country = card.merchantCountry, !country.isEmpty { fields.append(SummaryField(label: "Country", value: country)) }
    return fields
  }
}
