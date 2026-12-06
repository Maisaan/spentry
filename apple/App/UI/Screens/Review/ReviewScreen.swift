import SpentryCore
import SwiftUI

// Room for the keyboard toolbar plus a little space above it, so a focused field scrolls clear of the toolbar.
private let keyboardToolbarGap: CGFloat = 60

struct ReviewScreen: View {
  @Environment(AppSession.self) private var session
  @State private var messages = DatabaseQuery { try listSmsToReview($0) }
  @FocusState private var focusedField: ReviewField?

  var body: some View {
    content
      .navigationTitle("Review")
      .navigationBarTitleDisplayMode(.large)
      .background(Colors.background)
      .task { await messages.observe(session.database) }
  }

  @ViewBuilder
  private var content: some View {
    switch messages.state {
    case .loading:
      Color.clear
    case .error(let message):
      ReviewEmptyText(text: "Couldn't load messages: \(message)", isError: true)
    case .ready(let messages):
      list(reviewSections(messages))
    }
  }

  private func list(_ sections: [ReviewSection]) -> some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 0) {
        if sections.isEmpty { ReviewEmptyText(text: "Nothing to review.") }
        ForEach(sections) { section in
          ReviewSectionHeader(section: section)
          ForEach(Array(section.messages.enumerated()), id: \.element.id) { index, sms in
            card(sms, in: section)
              .padding(.top, index > 0 ? 12 : 0)
          }
        }
      }
      .padding(.horizontal, 20)
      .padding(.bottom, 32)
    }
    .scrollDismissesKeyboard(.interactively)
    .safeAreaInset(edge: .bottom, spacing: 0) {
      Color.clear.frame(height: focusedField == nil ? 0 : keyboardToolbarGap)
    }
    .toolbar {
      ToolbarItemGroup(placement: .keyboard) {
        KeyboardToolbarButtons(order: transferFieldOrder(sections), focusedField: $focusedField)
      }
    }
  }

  @ViewBuilder
  private func card(_ sms: SmsToReview, in section: ReviewSection) -> some View {
    if section.kind == .transfers, let bank = sms.possibleTransferBank {
      PossibleTransferCard(sms: sms, bank: bank, focusedField: $focusedField)
    } else if let password = sms.cardPassword {
      MissedPurchaseCard(sms: sms, password: password)
    } else {
      UnreadableSmsCard(sms: sms)
    }
  }
}

struct ReviewSection: Identifiable {
  enum Kind: String {
    case transfers, missed, unreadable
  }

  let kind: Kind
  let title: String
  let intro: String
  let messages: [SmsToReview]

  var id: Kind { kind }
}

private func reviewSections(_ messages: [SmsToReview]) -> [ReviewSection] {
  [
    ReviewSection(
      kind: .transfers,
      title: "Possible transfers",
      intro: "BML sends a one-time password for every transfer, but not the amount. Log it, or dismiss it if it was a login.",
      messages: messages.filter { $0.possibleTransferBank != nil }
    ),
    ReviewSection(
      kind: .missed,
      title: "Possible missed purchases",
      intro:
        "Your bank sent a card payment password, but no purchase SMS followed. Log it if you paid, or dismiss it if the payment didn’t go through.",
      messages: messages.filter { $0.cardPassword != nil }
    ),
    ReviewSection(
      kind: .unreadable,
      title: "Unreadable SMS",
      intro: "These didn’t match a BML or MIB purchase. If a real purchase shows up here, the bank changed its SMS format.",
      messages: messages.filter { $0.possibleTransferBank == nil && $0.cardPassword == nil }
    ),
  ].filter { !$0.messages.isEmpty }
}

private func transferFieldOrder(_ sections: [ReviewSection]) -> [ReviewField] {
  sections.filter { $0.kind == .transfers }.flatMap(\.messages).flatMap { [.recipient($0.id), .amount($0.id)] }
}

private struct ReviewSectionHeader: View {
  let section: ReviewSection

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(section.title)
        .appFont(size: 20, weight: .semibold)
        .foregroundStyle(Colors.label)
        .accessibilityAddTraits(.isHeader)
      Text(section.intro)
        .appFont(size: 15, lineHeight: 21)
        .foregroundStyle(Colors.secondaryLabel)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.top, 12)
    .padding(.bottom, 10)
  }
}

private struct ReviewEmptyText: View {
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

/// react-native-keyboard-controller's `KeyboardToolbar`: previous and next field, then Done.
private struct KeyboardToolbarButtons: View {
  let order: [ReviewField]
  var focusedField: FocusState<ReviewField?>.Binding

  private var index: Int? { focusedField.wrappedValue.flatMap { order.firstIndex(of: $0) } }

  var body: some View {
    Button("Previous field", systemImage: "chevron.up") { move(-1) }
      .disabled(index.map { $0 == 0 } ?? true)
    Button("Next field", systemImage: "chevron.down") { move(1) }
      .disabled(index.map { $0 == order.count - 1 } ?? true)
    Spacer()
    Button("Done") { focusedField.wrappedValue = nil }
  }

  private func move(_ step: Int) {
    guard let index, order.indices.contains(index + step) else { return }
    focusedField.wrappedValue = order[index + step]
  }
}
