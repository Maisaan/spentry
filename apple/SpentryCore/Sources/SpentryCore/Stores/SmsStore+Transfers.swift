import Foundation

public func logTransfer(_ db: SQLiteConnection, _ smsId: Int, _ transfer: TransferDetails) throws {
  try db.write {
    let sms = try db.first("SELECT body, received_at AS receivedAt FROM sms_messages WHERE id = ?", smsId)
    guard let sms, let bank = possibleTransferBank(sms.string("body")) else {
      throw SpentryError("That SMS is no longer waiting to be logged as a transfer.")
    }

    try db.run(
      """
      INSERT INTO transactions (sms_id, kind, bank, occurred_at, currency, amount_minor, merchant)
             VALUES (?, 'transfer', ?, ?, ?, ?, ?)
             ON CONFLICT (sms_id) DO NOTHING
      """,
      smsId,
      bank.rawValue,
      try passwordIssuedTimestamp(sms),
      transfer.currency,
      transfer.amountMinor,
      transfer.recipient
    )
  }
}

// The payment password doesn't name its bank; only BML has been seen sending it.
private let CARD_PASSWORD_BANK: Bank = .BML

public func logMissedPurchase(_ db: SQLiteConnection, _ smsId: Int) throws {
  try db.write {
    let sms = try db.first("SELECT body, received_at AS receivedAt FROM sms_messages WHERE id = ?", smsId)
    guard let sms, let password = parseCardPasswordSms(sms.string("body")) else {
      throw SpentryError("That SMS is no longer waiting to be logged as a purchase.")
    }

    try db.run(
      """
      INSERT INTO transactions (sms_id, kind, bank, occurred_at, currency, amount_minor, merchant)
             VALUES (?, 'card', ?, ?, ?, ?, ?)
             ON CONFLICT (sms_id) DO NOTHING
      """,
      smsId,
      CARD_PASSWORD_BANK.rawValue,
      try passwordIssuedTimestamp(sms),
      password.currency,
      password.amountMinor,
      password.merchant
    )
  }
}

/// `maldivesIsoTimestamp(passwordValidity(body, new Date(receivedAt)).issuedAt)`, which throws on an invalid date like `toISOString`.
private func passwordIssuedTimestamp(_ sms: Row) throws -> String {
  let issuedAt = passwordValidity(sms.string("body"), receivedAtText: sms.string("receivedAt")).issuedAt
  return maldivesIsoTimestamp(try validInstant(issuedAt))
}

// Fresh slips state times to the minute, and a transfer logged from its password SMS is timed when the password was issued.
private let SAME_TRANSFER_WINDOW_MS: EpochMs = 3 * 60_000
private let SLIP_TIME_ROUNDING_MS: EpochMs = 60_000

/// What a slip is matched against logged transfers by.
public struct TransferToMatch: Equatable, Sendable {
  public var bank: Bank
  public var occurredAt: String
  public var currency: String
  public var amountMinor: Int
  public var references: [String]

  public init(bank: Bank, occurredAt: String, currency: String, amountMinor: Int, references: [String]) {
    self.bank = bank
    self.occurredAt = occurredAt
    self.currency = currency
    self.amountMinor = amountMinor
    self.references = references
  }

  public init(_ slip: TransferSlip) {
    self.init(bank: slip.bank, occurredAt: slip.occurredAt, currency: slip.currency, amountMinor: slip.amountMinor, references: slip.references)
  }
}

private let SAME_TRANSFER = """
t.kind = 'transfer' AND t.bank = ?
  AND (
    t.reference_no IN (SELECT value FROM json_each(?))
    OR (t.currency = ? AND t.amount_minor = ? AND abs(julianday(t.occurred_at) - julianday(?)) * 86400000 <= ?)
  )
"""
private let NEAREST_FIRST = "ORDER BY abs(julianday(t.occurred_at) - julianday(?)) LIMIT 1"

private func sameTransferParams(_ transfer: TransferToMatch) -> [(any SQLParam)?] {
  [
    transfer.bank.rawValue, jsonStringify(transfer.references), transfer.currency, transfer.amountMinor, transfer.occurredAt,
    SAME_TRANSFER_WINDOW_MS, transfer.occurredAt,
  ]
}

/// `JSON.stringify` of an array of strings.
private func jsonStringify(_ strings: [String]) -> String {
  "[" + strings.map(jsonQuote).joined(separator: ",") + "]"
}

private func jsonQuote(_ text: String) -> String {
  var quoted = "\""
  for scalar in text.unicodeScalars {
    switch scalar {
    case "\"": quoted += "\\\""
    case "\\": quoted += "\\\\"
    case "\u{08}": quoted += "\\b"
    case "\u{0C}": quoted += "\\f"
    case "\n": quoted += "\\n"
    case "\r": quoted += "\\r"
    case "\t": quoted += "\\t"
    case _ where scalar.value < 0x20:
      let hex = String(scalar.value, radix: 16)
      quoted += "\\u" + String(repeating: "0", count: 4 - hex.count) + hex
    default: quoted.unicodeScalars.append(scalar)
    }
  }
  return quoted + "\""
}

/// A named transfer already logged that is probably the one on this slip: same id, or same amount at about the same time.
public func findTransferLikeSlip(_ db: SQLiteConnection, _ slip: TransferToMatch) throws -> StoredTransaction? {
  let row = try db.first(
    """
    SELECT \(TRANSACTION_COLUMNS) FROM \(TRANSACTIONS_WITH_NAMES)
         WHERE \(SAME_TRANSFER) AND t.merchant <> '' \(NEAREST_FIRST)
    """,
    sameTransferParams(slip)
  )
  guard let transaction = try row.map(toStoredTransaction), case .transfer = transaction.kind else { return nil }
  return transaction
}

public struct SlipTransferEntry: Equatable, Sendable {
  public var bank: Bank
  public var merchant: String
  public var currency: String
  public var amountMinor: Int
  public var isSelfTransfer: Bool
  /// Nil keeps the category the texted transfer already has.
  public var category: CategoryId?
  public var occurredAt: EpochMs
  public var slipText: String
  public var slip: SlipTiming

  public struct SlipTiming: Equatable, Sendable {
    public var occurredAt: String
    public var references: [String]

    public init(occurredAt: String, references: [String]) {
      self.occurredAt = occurredAt
      self.references = references
    }
  }

  public init(
    bank: Bank, merchant: String, currency: String, amountMinor: Int, isSelfTransfer: Bool, category: CategoryId?,
    occurredAt: EpochMs, slipText: String, slip: SlipTiming
  ) {
    self.bank = bank
    self.merchant = merchant
    self.currency = currency
    self.amountMinor = amountMinor
    self.isSelfTransfer = isSelfTransfer
    self.category = category
    self.occurredAt = occurredAt
    self.slipText = slipText
    self.slip = slip
  }
}

/// Names the matching transfer the bank already texted, if any. Otherwise logs a new one,
/// taking over its waiting password SMS, if there is one, so it leaves the review list.
/// Matching goes by the slip's own time and ids, which the review sheet can't change.
public func logSlipTransfer(_ db: SQLiteConnection, _ entry: SlipTransferEntry) throws {
  let slipOccurredAt = entry.slip.occurredAt
  let references = entry.slip.references
  try db.write {
    let texted = try db.first(
      "SELECT t.id FROM transactions t WHERE \(SAME_TRANSFER) AND t.merchant = '' \(NEAREST_FIRST)",
      sameTransferParams(
        TransferToMatch(bank: entry.bank, occurredAt: slipOccurredAt, currency: entry.currency, amountMinor: entry.amountMinor, references: references)
      )
    )
    if let texted {
      // A lending you marked outranks the slip's guess that the money went to your own account.
      try db.run(
        """
        UPDATE transactions
                 SET merchant = ?, category = COALESCE(?, category), slip_text = ?,
                     is_self_transfer = (? AND NOT EXISTS (SELECT 1 FROM lendings WHERE transaction_id = transactions.id))
                 WHERE id = ?
        """,
        entry.merchant,
        entry.category?.rawValue,
        entry.slipText,
        entry.isSelfTransfer ? 1 : 0,
        texted.int("id")
      )
      return
    }

    try db.run(
      """
      INSERT INTO transactions (
               sms_id, kind, bank, occurred_at, currency, amount_minor, merchant, reference_no, category, slip_text,
               is_self_transfer
             ) VALUES (?, 'transfer', ?, ?, ?, ?, ?, ?, ?, ?, ?)
      """,
      try findPasswordSmsForTransfer(db, entry.bank, parseInstant(slipOccurredAt)),
      entry.bank.rawValue,
      maldivesIsoTimestamp(try validInstant(entry.occurredAt)),
      entry.currency,
      entry.amountMinor,
      entry.merchant,
      references.first,
      entry.category?.rawValue,
      entry.slipText,
      entry.isSelfTransfer ? 1 : 0
    )
  }
}

/// Only a transfer can be a self transfer, and then it can't be a lending.
public func setSelfTransfer(_ db: SQLiteConnection, _ transactionId: Int, _ isSelfTransfer: Bool) throws {
  try db.write {
    let row = try findTransactionKind(db, transactionId)
    if row.kind != "transfer" { throw SpentryError("Only transfers can be self transfers.") }
    if isSelfTransfer { try db.run("DELETE FROM lendings WHERE transaction_id = ?", transactionId) }
    try db.run("UPDATE transactions SET is_self_transfer = ? WHERE id = ?", isSelfTransfer ? 1 : 0, transactionId)
  }
}

// A slip pasted before its SMS arrived already holds the transfer, so the SMS joins it.
func recordSmsTransfer(_ db: SQLiteConnection, _ smsId: Int, _ transfer: SmsTransfer) throws {
  let references = transfer.referenceNo.map { $0.isEmpty ? [] : [$0] } ?? []
  let fromSlip = try db.first(
    "SELECT t.id FROM transactions t WHERE \(SAME_TRANSFER) AND t.sms_id IS NULL AND t.slip_text IS NOT NULL \(NEAREST_FIRST)",
    sameTransferParams(
      TransferToMatch(bank: transfer.bank, occurredAt: transfer.occurredAt, currency: transfer.currency, amountMinor: transfer.amountMinor, references: references)
    )
  )
  if let fromSlip {
    try db.run("UPDATE transactions SET sms_id = ?, occurred_at = ? WHERE id = ?", smsId, transfer.occurredAt, fromSlip.int("id"))
    return
  }
  try db.run(
    """
    INSERT INTO transactions (sms_id, kind, bank, occurred_at, currency, amount_minor, merchant, reference_no)
         VALUES (?, 'transfer', ?, ?, ?, ?, '', ?)
    """,
    smsId,
    transfer.bank.rawValue,
    transfer.occurredAt,
    transfer.currency,
    transfer.amountMinor,
    transfer.referenceNo
  )
}

private func findPasswordSmsForTransfer(_ db: SQLiteConnection, _ bank: Bank, _ occurredAt: EpochMs?) throws -> Int? {
  let password = try listUnrecognizedSms(db).first { sms in
    if sms.possibleTransferBank != bank { return false }
    let validity = passwordValidity(sms.body, receivedAtText: sms.receivedAt)
    guard let time = occurredAt, let issuedAt = validity.issuedAt, let expiresAt = validity.expiresAt else { return false }
    return time >= issuedAt - SLIP_TIME_ROUNDING_MS && time <= expiresAt
  }
  return password?.id
}
