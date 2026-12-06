import Foundation
import SpentryCore

struct ParityReport {
  let json: JSONValue
  let mismatchCount: Int
}

private struct StoredSms {
  let id: Int
  let body: String
  let receivedAt: String
  let wasPasted: Bool
  let transaction: Row?
}

/// One SMS whose stored transaction differs from a fresh Swift parse, in a way `src/db/sms-store.ts` explains.
private struct Expected {
  let reason: String
  let fields: [String]
}

/// Parses every stored SMS the way ingestion does and compares the result with the transaction stored for it.
func parity(_ db: SQLiteConnection) throws -> ParityReport {
  let rows = try db.rows(
    """
    SELECT s.id AS s_id, s.body AS s_body, s.received_at AS s_received_at, s.was_pasted AS s_was_pasted, t.*
    FROM sms_messages s LEFT JOIN transactions t ON t.sms_id = s.id
    ORDER BY s.id
    """
  )
  let messages = rows.map { row in
    StoredSms(
      id: row.int("s_id"), body: row.string("s_body"), receivedAt: row.string("s_received_at"),
      wasPasted: row.bool("s_was_pasted"), transaction: row.optionalInt("id") == nil ? nil : row
    )
  }

  var matched: [JSONValue] = []
  var mismatches: [JSONValue] = []
  var expected: [JSONValue] = []
  var waiting: [JSONValue] = []

  for sms in messages {
    let outcome = compare(sms)
    var record: [String: JSONValue] = [
      "smsId": .int(sms.id),
      "receivedAt": .string(sms.receivedAt),
      "wasPasted": .bool(sms.wasPasted),
      "transactionId": .optional(sms.transaction?.optionalInt("id")),
      "body": .string(sms.body),
    ]
    switch outcome {
    case .matched(let kind):
      matched.append(.object(["smsId": .int(sms.id), "kind": .string(kind)]))
    case .mismatch(let problem, let differences):
      record["problem"] = .string(problem)
      record["differences"] = .object(differences)
      mismatches.append(.object(record))
    case .expected(let notes, let differences):
      record["reasons"] = .array(notes.map { .object(["reason": .string($0.reason), "fields": .array($0.fields.map(JSONValue.string))]) })
      record["differences"] = .object(differences)
      expected.append(.object(record))
    case .waiting(let type):
      waiting.append(.object(["smsId": .int(sms.id), "type": .string(type), "receivedAt": .string(sms.receivedAt)]))
    }
  }

  let pasted = messages.filter(\.wasPasted).map { JSONValue.int($0.id) }
  return ParityReport(
    json: .object([
      "passed": .bool(mismatches.isEmpty),
      "summary": .object([
        "sms": .int(messages.count),
        "matchedFreshParse": .int(matched.count),
        "expectedDifferences": .int(expected.count),
        "waitingForReview": .int(waiting.count),
        "mismatches": .int(mismatches.count),
        "pasted": .int(pasted.count),
      ]),
      "mismatches": .array(mismatches),
      "expectedDifferences": .array(expected),
      "waitingForReview": .array(waiting),
      "pastedSmsIds": .array(pasted),
    ]),
    mismatchCount: mismatches.count
  )
}

private enum Outcome {
  case matched(String)
  case mismatch(String, [String: JSONValue])
  case expected([Expected], [String: JSONValue])
  case waiting(String)
}

private func field(_ name: String, stored: SQLValue, parsed: (any SQLParam)?) -> (String, JSONValue)? {
  let parsedValue = parsed?.sqlValue ?? .null
  if stored == parsedValue { return nil }
  return (name, .object(["stored": displayValue(stored), "parsed": displayValue(parsedValue)]))
}

private func compare(_ sms: StoredSms) -> Outcome {
  let body = sms.body
  if let card = parseCardTransactionSms(body) {
    guard let t = sms.transaction else {
      return .mismatch("Parses as a card purchase but has no transaction; the next launch's reparse would add one.", [:])
    }
    guard t.string("kind") == "card" else {
      return .mismatch("Parses as a card purchase but is stored as a \(t.string("kind")).", [:])
    }
    let exact = [
      field("bank", stored: t["bank"], parsed: card.bank.rawValue),
      field("card_last4", stored: t["card_last4"], parsed: card.cardLast4),
      field("occurred_at", stored: t["occurred_at"], parsed: card.occurredAt),
      field("merchant_country", stored: t["merchant_country"], parsed: card.merchantCountry),
      field("reference_no", stored: t["reference_no"], parsed: card.referenceNo),
      field("approval_code", stored: t["approval_code"], parsed: card.approvalCode),
    ].compactMap { $0 }
    let renamed = field("merchant", stored: t["merchant"], parsed: card.merchant)
    let edited = editedAmount(t, currency: card.currency, amountMinor: card.amountMinor)
    if !exact.isEmpty {
      return .mismatch("The card purchase differs from a fresh parse.", Dictionary(uniqueKeysWithValues: exact + edited + [renamed].compactMap { $0 }))
    }
    var notes: [Expected] = []
    if renamed != nil {
      notes.append(Expected(reason: earlyRenameReason, fields: ["merchant"]))
    }
    if !edited.isEmpty {
      notes.append(Expected(reason: "Amount or currency you edited (editTransaction changes only the stored amount).", fields: edited.map(\.0)))
    }
    if notes.isEmpty { return .matched("card") }
    return .expected(notes, Dictionary(uniqueKeysWithValues: edited + [renamed].compactMap { $0 }))
  }

  if let transfer = parseTransferSms(body) {
    guard let t = sms.transaction else {
      return .mismatch("Parses as a transfer but has no transaction; the next launch's reparse would add one.", [:])
    }
    guard t.string("kind") == "transfer" else {
      return .mismatch("Parses as a transfer but is stored as a \(t.string("kind")).", [:])
    }
    let exact = [
      field("bank", stored: t["bank"], parsed: transfer.bank.rawValue),
      field("occurred_at", stored: t["occurred_at"], parsed: transfer.occurredAt),
    ].compactMap { $0 }
    if !exact.isEmpty {
      return .mismatch("The transfer differs from a fresh parse.", Dictionary(uniqueKeysWithValues: exact))
    }
    var notes: [Expected] = []
    var differences: [(String, JSONValue)] = []
    if let reference = field("reference_no", stored: t["reference_no"], parsed: transfer.referenceNo) {
      guard t.optionalString("slip_text") != nil else {
        return .mismatch("The transfer's reference differs from a fresh parse.", Dictionary(uniqueKeysWithValues: [reference]))
      }
      notes.append(Expected(reason: "Logged from a slip before its SMS arrived; the transfer keeps the slip's reference.", fields: ["reference_no"]))
      differences.append(reference)
    }
    let edited = editedAmount(t, currency: transfer.currency, amountMinor: transfer.amountMinor)
    if !edited.isEmpty {
      notes.append(Expected(reason: "Amount or currency you edited.", fields: edited.map(\.0)))
      differences += edited
    }
    if t.string("merchant") != "" {
      notes.append(Expected(reason: "Named by you or by a slip (the SMS doesn't say who received it).", fields: ["merchant"]))
      differences.append(("merchant", .object(["stored": .string(t.string("merchant")), "parsed": .string("")])))
    }
    return notes.isEmpty ? .matched("transfer") : .expected(notes, Dictionary(uniqueKeysWithValues: differences))
  }

  let password = parseCardPasswordSms(body)
  let otpBank = possibleTransferBank(body)
  guard let t = sms.transaction else {
    if otpBank != nil { return .waiting("possible transfer") }
    if password != nil { return .waiting("card password without its purchase") }
    if isIgnoredSms(body) { return .waiting("ignored type (stored before it was ignored)") }
    return .waiting("unreadable")
  }

  let issuedAt = parseInstant(sms.receivedAt).map { maldivesIsoTimestamp(passwordValidity(body, receivedAt: $0).issuedAt) }
  if let password, t.string("kind") == "card", t.optionalString("approval_code") == nil {
    let exact = [
      field("bank", stored: t["bank"], parsed: Bank.BML.rawValue),
      field("merchant", stored: t["merchant"], parsed: password.merchant),
      field("occurred_at", stored: t["occurred_at"], parsed: issuedAt),
    ].compactMap { $0 }
    if !exact.isEmpty {
      return .mismatch("The purchase logged from this card password differs from what logMissedPurchase stores.", Dictionary(uniqueKeysWithValues: exact))
    }
    var notes = [Expected(reason: "Purchase logged from its card password (logMissedPurchase); its purchase SMS never came.", fields: [])]
    let edited = editedAmount(t, currency: password.currency, amountMinor: password.amountMinor)
    if !edited.isEmpty { notes.append(Expected(reason: "Amount or currency you edited.", fields: edited.map(\.0))) }
    return .expected(notes, Dictionary(uniqueKeysWithValues: edited))
  }

  if let otpBank, t.string("kind") == "transfer" {
    if let bank = field("bank", stored: t["bank"], parsed: otpBank.rawValue) {
      return .mismatch("The transfer logged from this one-time password has another bank.", Dictionary(uniqueKeysWithValues: [bank]))
    }
    if t.optionalString("slip_text") != nil {
      return .expected(
        [Expected(reason: "Transfer logged from a slip, which took over this waiting one-time password SMS.", fields: ["occurred_at", "currency", "amount_minor", "merchant"])],
        [:]
      )
    }
    var notes = [
      Expected(reason: "Transfer you logged from a BML one-time password (logTransfer): recipient and amount are yours.", fields: ["currency", "amount_minor", "merchant"])
    ]
    var differences: [String: JSONValue] = [:]
    if let time = field("occurred_at", stored: t["occurred_at"], parsed: issuedAt) {
      let receivedLocal = parseInstant(sms.receivedAt).map(maldivesIsoTimestamp)
      guard field("occurred_at", stored: t["occurred_at"], parsed: receivedLocal) == nil else {
        return .mismatch("The transfer logged from this one-time password isn't timed when the password was issued.", Dictionary(uniqueKeysWithValues: [time]))
      }
      notes.append(Expected(reason: transferTimedAtReceiptReason, fields: ["occurred_at"]))
      differences[time.0] = time.1
    }
    return .expected(notes, differences)
  }

  return .mismatch(
    "Has a \(t.string("kind")) transaction, but the Swift parsers don't recognize the SMS.",
    ["storedKind": .string(t.string("kind"))]
  )
}

// Builds from 133b0b0 to 28c5750 (28 Nov 2026) wrote a card rename into transactions.merchant; later ones use merchant_profiles.
private let earlyRenameReason =
  "Card purchase renamed by an early build (28 Nov 2026) that wrote renames into the transaction; check it's a name you chose."
// Before bbc55ac (3 Dec 2026) logTransfer timed the transfer when the password SMS was received.
private let transferTimedAtReceiptReason =
  "Logged by a build before 3 Dec 2026, which timed a transfer when its password SMS arrived rather than when the password was issued."

private func editedAmount(_ t: Row, currency: String, amountMinor: Int) -> [(String, JSONValue)] {
  [
    field("currency", stored: t["currency"], parsed: currency),
    field("amount_minor", stored: t["amount_minor"], parsed: amountMinor),
  ].compactMap { $0 }
}
