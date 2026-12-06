import SpentryCore
import SwiftUI

private let alwaysOfferedCurrencies = [homeCurrency, "USD"]

/// Adds cash spending, or a transfer read from a pasted slip once you've checked it.
struct AddScreen: View {
  let slip: SlipDraft?

  @Environment(AppSession.self) private var session
  @Environment(Router.self) private var router
  @State private var amountText: String
  @State private var currency: String
  @State private var merchant: String
  @State private var occurredAt: Date
  @State private var pickedCategory: CategoryId?
  @State private var isSelfTransfer: Bool
  @State private var isSaving = false
  @State private var lastCashCategory = LastCashCategoryQuery()
  @FocusState private var focusedField: Field?

  private enum Field {
    case amount, merchant
  }

  init(slip: SlipDraft?) {
    self.slip = slip
    _amountText = State(initialValue: slip.map { amountFixed2($0.amountMinor) } ?? "")
    _currency = State(initialValue: slip?.currency ?? homeCurrency)
    _merchant = State(initialValue: slip?.recipient ?? "")
    _occurredAt = State(initialValue: slip.flatMap { parseInstant($0.occurredAt) }.map(dateOf) ?? Date())
    _isSelfTransfer = State(initialValue: slip?.isSelfTransfer ?? false)
  }

  private var category: CategoryId {
    pickedCategory ?? (slip != nil ? .transfers : (lastCashCategory.category(for: merchant) ?? guessCategory(merchant)))
  }

  private var amount: ParsedAmount? { parseAmount(amountText, defaultCurrency: currency) }
  private var canSave: Bool { !merchant.jsTrimmed.isEmpty && amount != nil && !isSaving }

  var body: some View {
    // Inside a scroll view the sheet insets for the keyboard instead of lifting its content off the top, so the
    // top bar stays put and the keyboard covers the category tray, as in Expo.
    ScrollView {
      form.containerRelativeFrame(.vertical)
    }
    .scrollDisabled(true)
    .ignoresSafeArea(edges: .bottom)
  }

  private var form: some View {
    VStack(spacing: 0) {
      SheetTopBar(title: slip.map { "\($0.bank.rawValue) transfer" } ?? "Cash spending") {
        GlassButton("Cancel") { router.back() }
      } trailing: {
        GlassButton("Add", prominent: true, isDisabled: !canSave, action: save)
      }

      entry
        .frame(maxHeight: .infinity)
        .padding(.bottom, 12)

      AddCategoryTray(selected: category == .other && pickedCategory == nil ? nil : category) { pickedCategory = $0 }
    }
    .padding(.horizontal, 20)
    .padding(.top, 18)
    .background {
      Color.clear
        .contentShape(Rectangle())
        .onTapGesture { focusedField = nil }
        .accessibilityHidden(true)
    }
    .toolbar {
      ToolbarItemGroup(placement: .keyboard) {
        Spacer()
        GlassButton("Done") { focusedField = nil }
      }
    }
    .task(id: slip == nil ? merchant.jsTrimmed : "") {
      await lastCashCategory.observe(session.database, name: slip == nil ? merchant.jsTrimmed : "")
    }
    .onAppear { if slip == nil { focusedField = .amount } }
  }

  private var entry: some View {
    VStack(spacing: 0) {
      VStack(spacing: 6) {
        CurrencyMenu(currency: $currency)
        TextField("", text: $amountText, prompt: Text("0.00").foregroundStyle(Colors.secondaryLabel))
          .appFont(size: 64, weight: .semibold)
          .monospacedDigit()
          .tracking(-1)
          .foregroundStyle(Colors.label)
          .multilineTextAlignment(.center)
          .padding(.vertical, 4)
          .keyboardType(.decimalPad)
          .focused($focusedField, equals: .amount)
          .accessibilityLabel("Amount in \(currency)")
        PaidToField(merchant: $merchant, isFocused: focusedField == .merchant)
          .focused($focusedField, equals: .merchant)
          .padding(.top, 10)
      }

      DatePicker("", selection: $occurredAt, in: ...Date(), displayedComponents: [.date, .hourAndMinute])
        .labelsHidden()
        .datePickerStyle(.compact)
        .padding(.top, 24)

      if slip != nil {
        HStack(spacing: 10) {
          Text("Self transfer").appFont(size: 15).foregroundStyle(Colors.secondaryLabel)
          NativeSwitch(label: "Self transfer", isOn: $isSelfTransfer)
        }
        .padding(.top, 16)
      }
    }
  }

  private func save() {
    guard let amount, !isSaving else { return }
    isSaving = true
    let write = makeWrite(amount: amount)
    Task {
      defer { isSaving = false }
      do {
        try await session.database.run(write)
        router.back()
      } catch {
        showAlert("Couldn’t add it", describeError(error))
      }
    }
  }

  private func makeWrite(amount: ParsedAmount) -> @Sendable (SQLiteConnection) throws -> Void {
    let merchant = merchant.jsTrimmed
    let occurredAt = epochMs(occurredAt)
    guard let slip else {
      let entry = CashEntry(
        merchant: merchant, currency: amount.currency, amountMinor: amount.amountMinor, category: category, occurredAt: occurredAt
      )
      return { try addCashTransaction($0, entry) }
    }
    let entry = SlipTransferEntry(
      bank: slip.bank, merchant: merchant, currency: amount.currency, amountMinor: amount.amountMinor,
      isSelfTransfer: isSelfTransfer, category: pickedCategory, occurredAt: occurredAt, slipText: slip.text,
      slip: SlipTransferEntry.SlipTiming(occurredAt: slip.occurredAt, references: slip.references)
    )
    return { try logSlipTransfer($0, entry) }
  }
}

private struct PaidToField: View {
  @Binding var merchant: String
  let isFocused: Bool

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
    FractionOfWidth(0.8) {
      field(shape)
    }
  }

  private func field(_ shape: RoundedRectangle) -> some View {
    TextField("", text: $merchant, prompt: Text("Paid to…").foregroundStyle(Colors.secondaryLabel))
      .appFont(size: 17)
      .foregroundStyle(Colors.label)
      .multilineTextAlignment(.center)
      .textInputAutocapitalization(.words)
      .submitLabel(.done)
      .padding(.vertical, 12)
      .padding(.horizontal, 14)
      .background(Colors.groupedFill, in: shape)
      .overlay { shape.strokeBorder(isFocused ? Colors.accent : .clear, lineWidth: 1.5) }
      .accessibilityLabel("Paid to")
  }
}

/// React Native's `width: '80%'`: the child takes a fraction of the width its parent offers, centred.
private struct FractionOfWidth: Layout {
  let fraction: CGFloat

  init(_ fraction: CGFloat) {
    self.fraction = fraction
  }

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let width = proposal.width ?? 0
    let height = subviews.map { $0.sizeThatFits(ProposedViewSize(width: width * fraction, height: nil)).height }.max() ?? 0
    return CGSize(width: width, height: height)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    for subview in subviews {
      subview.place(
        at: CGPoint(x: bounds.midX, y: bounds.midY),
        anchor: .center,
        proposal: ProposedViewSize(width: bounds.width * fraction, height: bounds.height)
      )
    }
  }
}

private struct CurrencyMenu: View {
  @Binding var currency: String

  @Environment(AppSession.self) private var session
  @State private var used = DatabaseQuery { try listUsedCurrencies($0) }

  private var offered: [String] {
    var seen = Set<String>()
    return (alwaysOfferedCurrencies + (used.value ?? [])).filter { seen.insert($0).inserted }
  }

  var body: some View {
    Menu {
      ForEach(offered, id: \.self) { option in
        Button {
          currency = option
        } label: {
          if option == currency {
            Label { Text(option) } icon: { Image(IconsaxSymbol.check) }
          } else {
            Text(option)
          }
        }
      }
    } label: {
      HStack(spacing: 4) {
        Text(currency)
        Image(IconsaxSymbol.arrowDown).font(.system(size: 11))
      }
    }
    .buttonStyle(.glass)
    .controlSize(.small)
    .task { await used.observe(session.database) }
  }
}

private struct AddCategoryTray: View {
  let selected: CategoryId?
  let onPick: (CategoryId) -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Hairline()
      Text("Category")
        .appFont(size: 13, weight: .semibold)
        .foregroundStyle(Colors.secondaryLabel)
        .padding(.leading, 12)
        .padding(.bottom, 6)
        .padding(.top, 12)
      CategoryGrid(selected: selected, onPick: onPick, compact: true)
    }
    .padding(.bottom, 34)
    .padding(.horizontal, -8)
  }
}

/// `useLastCashCategory`: the category last given to cash spending with this name, once it's loaded for this name.
@Observable
@MainActor
private final class LastCashCategoryQuery {
  struct Loaded: Sendable {
    let name: String
    let category: CategoryId?
  }

  private let query = DatabaseQuery<Loaded?> { _ in nil }

  func category(for merchant: String) -> CategoryId? {
    guard let loaded = query.value ?? nil, loaded.name == merchant.jsTrimmed else { return nil }
    return loaded.category
  }

  func observe(_ database: Database, name: String) async {
    await query.observe(database) { db in
      Loaded(name: name, category: name.isEmpty ? nil : try lastCashCategoryFor(db, name))
    }
  }
}

/// `(amountMinor / 100).toFixed(2)`, exact for any whole number of minor units.
private func amountFixed2(_ amountMinor: Int) -> String {
  let sign = amountMinor < 0 ? "-" : ""
  let magnitude = amountMinor.magnitude
  let cents = magnitude % 100
  return "\(sign)\(magnitude / 100).\(cents < 10 ? "0" : "")\(cents)"
}

private func dateOf(_ instant: EpochMs) -> Date {
  Date(timeIntervalSince1970: Double(instant) / 1000)
}

/// `date.getTime()`: whole milliseconds.
private func epochMs(_ date: Date) -> EpochMs {
  EpochMs((date.timeIntervalSince1970 * 1000).rounded(.down))
}
