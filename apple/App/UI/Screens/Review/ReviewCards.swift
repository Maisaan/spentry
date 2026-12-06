import SpentryCore
import SwiftUI
import UIKit

enum ReviewField: Hashable {
  case recipient(Int)
  case amount(Int)
}

struct PossibleTransferCard: View {
  let sms: SmsToReview
  let bank: Bank
  var focusedField: FocusState<ReviewField?>.Binding

  @Environment(AppSession.self) private var session
  @State private var recipient = ""
  @State private var amountText = ""

  private var amount: ParsedAmount? { parseAmount(amountText) }
  private var canSave: Bool { !recipient.jsTrimmed.isEmpty && amount != nil }

  var body: some View {
    ReviewCard {
      ReviewMeta(text: "\(bank.rawValue) one-time password · \(receivedText(sms.passwordIssuedAt ?? sms.receivedAt))")
      if let purchase = sms.nearbyCardPurchase { NearbyCardPurchaseLink(purchase: purchase) }
      VStack(spacing: 8) {
        ReviewInput(placeholder: "Paid to", text: $recipient)
          .textInputAutocapitalization(.words)
          .submitLabel(.next)
          .focused(focusedField, equals: .recipient(sms.id))
          .onSubmit { focusedField.wrappedValue = .amount(sms.id) }
        ReviewInput(placeholder: "Amount (MVR)", text: $amountText)
          .keyboardType(.decimalPad)
          .focused(focusedField, equals: .amount(sms.id))
      }
      .padding(.top, 4)
      ReviewActions {
        GlassButton("Not a transfer", fullWidth: true) { dismissSms(session.database, sms.id) }
        GlassButton("Save", prominent: true, fullWidth: true, isDisabled: !canSave, action: save)
      }
    }
  }

  private func save() {
    guard let amount else { return }
    let details = TransferDetails(recipient: recipient.jsTrimmed, currency: amount.currency, amountMinor: amount.amountMinor)
    let id = sms.id
    let database = session.database
    Task {
      do {
        try await database.run { try logTransfer($0, id, details) }
      } catch {
        showAlert("Couldn’t log the transfer", describeError(error))
      }
    }
  }
}

private struct NearbyCardPurchaseLink: View {
  let purchase: StoredTransaction
  @Environment(Router.self) private var router

  var body: some View {
    let description = "\(purchase.merchant) · \(formatMoney(purchase)) at \(purchaseTimeText(purchase.occurredAt))"
    Button {
      router.present(.transaction(id: purchase.id))
    } label: {
      HStack(spacing: 8) {
        VStack(alignment: .leading, spacing: 2) {
          Text("Possible card purchase")
            .appFont(size: 15, weight: .semibold)
            .foregroundStyle(Colors.tint)
          Text(description)
            .appFont(size: 13)
            .foregroundStyle(Colors.secondaryLabel)
            .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        Chevron()
      }
      .padding(.horizontal, 12)
      .padding(.vertical, 10)
      .background(Colors.fill, in: RoundedRectangle(cornerRadius: 10))
    }
    .buttonStyle(PressDimButtonStyle())
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Possible card purchase: \(description)")
    .accessibilityAddTraits(.isLink)
  }
}

struct MissedPurchaseCard: View {
  let sms: SmsToReview
  let password: CardPassword
  @Environment(AppSession.self) private var session

  var body: some View {
    let money = formatMoney(CurrencyTotal(currency: password.currency, amountMinor: password.amountMinor))
    ReviewCard {
      ReviewMeta(text: "Card payment password · \(receivedText(sms.passwordIssuedAt ?? sms.receivedAt))")
      ReviewBody(text: "\(money) at \(password.merchant)")
      ReviewActions {
        GlassButton("Dismiss", fullWidth: true) { dismissSms(session.database, sms.id) }
        GlassButton("Log purchase", prominent: true, fullWidth: true, action: logPurchase)
      }
    }
  }

  private func logPurchase() {
    let id = sms.id
    let database = session.database
    Task {
      do {
        try await database.run { try logMissedPurchase($0, id) }
      } catch {
        showAlert("Couldn’t log the purchase", describeError(error))
      }
    }
  }
}

struct UnreadableSmsCard: View {
  let sms: SmsToReview
  @Environment(AppSession.self) private var session

  var body: some View {
    ReviewCard {
      ReviewMeta(text: receivedText(sms.receivedAt))
      ReviewBody(text: sms.body).textSelection(.enabled)
      ReviewActions {
        GlassButton("Copy", fullWidth: true) { UIPasteboard.general.string = sms.body }
        GlassButton("Dismiss", fullWidth: true) { dismissSms(session.database, sms.id) }
      }
    }
  }
}

@MainActor
private func dismissSms(_ database: Database, _ smsId: Int) {
  Task {
    do {
      try await database.run { try deleteUnrecognizedSms($0, smsId) }
    } catch {
      showAlert("Couldn’t dismiss the SMS", describeError(error))
    }
  }
}

private struct ReviewCard<Content: View>: View {
  @ViewBuilder let content: Content

  var body: some View {
    VStack(alignment: .leading, spacing: 8) { content }
      .padding(14)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Colors.groupedFill, in: RoundedRectangle(cornerRadius: 14))
  }
}

private struct ReviewMeta: View {
  let text: String

  var body: some View {
    Text(text).appFont(size: 13).foregroundStyle(Colors.secondaryLabel)
  }
}

private struct ReviewBody: View {
  let text: String

  var body: some View {
    Text(text).appFont(size: 16, lineHeight: 22).foregroundStyle(Colors.label)
  }
}

private struct ReviewInput: View {
  let placeholder: String
  @Binding var text: String

  var body: some View {
    TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(Colors.secondaryLabel))
      .appFont(size: 16)
      .foregroundStyle(Colors.label)
      .padding(.horizontal, 12)
      .padding(.vertical, 11)
      .background(Colors.background, in: RoundedRectangle(cornerRadius: 10))
  }
}

/// `styles.actions`: equal-width buttons side by side.
private struct ReviewActions<Buttons: View>: View {
  @ViewBuilder let buttons: Buttons

  var body: some View {
    HStack(spacing: 8) { buttons }
      .padding(.top, 6)
  }
}

// The Expo app's Intl en-GB medium date and short time showed "1 Dec 2026 at 19:52", in the device's time zone.
// These patterns pin that output.
@MainActor private let receivedFormatter: DateFormatter = {
  let formatter = DateFormatter()
  formatter.locale = Locale(identifier: "en_GB")
  formatter.dateFormat = "d MMM y 'at' HH:mm"
  return formatter
}()

@MainActor private let purchaseTimeFormatter: DateFormatter = {
  let formatter = DateFormatter()
  formatter.locale = Locale(identifier: "en_GB")
  formatter.dateFormat = "HH:mm"
  return formatter
}()

@MainActor private func receivedText(_ isoInstant: String) -> String {
  formatInstant(isoInstant, with: receivedFormatter)
}

@MainActor private func purchaseTimeText(_ isoInstant: String) -> String {
  formatInstant(isoInstant, with: purchaseTimeFormatter)
}

@MainActor private func formatInstant(_ isoInstant: String, with formatter: DateFormatter) -> String {
  guard let instant = parseInstant(isoInstant) else { return "" }
  formatter.timeZone = .current
  return formatter.string(from: Date(timeIntervalSince1970: Double(instant) / 1000))
}
