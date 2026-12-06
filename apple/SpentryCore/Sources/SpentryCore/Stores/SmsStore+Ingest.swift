import Foundation

public struct IngestedSms: Equatable, Sendable {
  public var isNew: Bool
}

@discardableResult
public func ingestSms(
  _ db: SQLiteConnection,
  _ body: String,
  _ receivedAt: EpochMs,
  _ parse: SmsParser = parseCardTransactionSms
) throws -> IngestedSms {
  try storeSms(db, body: body, receivedAt: receivedAt, wasPasted: false, parse)
}

public func logPastedSms(
  _ db: SQLiteConnection,
  _ body: String,
  _ pastedAt: EpochMs,
  _ parse: SmsParser = parseCardTransactionSms
) throws -> PastedSmsOutcome {
  let text = body.jsTrimmed
  if try parse(text) == nil && parseTransferSms(text) == nil { return .unrecognized }
  let stored = try storeSms(db, body: body, receivedAt: pastedAt, wasPasted: true, parse)
  return stored.isNew ? .logged : .alreadyLogged
}

private func storeSms(_ db: SQLiteConnection, body: String, receivedAt: EpochMs, wasPasted: Bool, _ parse: SmsParser) throws -> IngestedSms {
  let text = body.jsTrimmed
  if isIgnoredSms(text) { return IngestedSms(isNew: false) }
  let isNew = try db.write {
    let inserted = try db.run(
      "INSERT INTO sms_messages (body, received_at, was_pasted) VALUES (?, ?, ?) ON CONFLICT (body) DO NOTHING",
      text,
      try jsToISOString(receivedAt),
      wasPasted ? 1 : 0
    )
    guard inserted.changes > 0 else { return false }
    let smsId = Int(inserted.lastInsertRowId)

    if let transaction = try parse(text) {
      try recordCardPurchase(db, smsId, transaction)
      try deleteScanToPayPasswords(db, transaction.bank, receivedAt)
    } else if let transfer = parseTransferSms(text) {
      try recordSmsTransfer(db, smsId, transfer)
    }
    try deleteCardPasswordsWithPurchase(db)
    return true
  }
  return IngestedSms(isNew: isNew)
}

private func deleteScanToPayPasswords(_ db: SQLiteConnection, _ bank: Bank, _ purchaseReceivedAt: EpochMs) throws {
  let recentUnrecognized = try db.rows(
    "SELECT s.id, s.body \(UNRECOGNIZED_SMS) AND s.received_at BETWEEN ? AND ?",
    try jsToISOString(purchaseReceivedAt - scanToPayWindowMs),
    try jsToISOString(purchaseReceivedAt)
  )
  for sms in recentUnrecognized where possibleTransferBank(sms.string("body")) == bank {
    try db.run("DELETE FROM sms_messages WHERE id = ?", sms.int("id"))
  }
}

private func deleteCardPasswordsWithPurchase(_ db: SQLiteConnection) throws {
  for sms in try listUnrecognizedSms(db) {
    guard let cardPassword = sms.cardPassword else { continue }
    let validity = passwordValidity(sms.body, receivedAtText: sms.receivedAt)
    if try hasPurchaseForCardPassword(db, cardPassword, validity) {
      try db.run("DELETE FROM sms_messages WHERE id = ?", sms.id)
    }
  }
}

// MIB states purchase times to the minute, so a purchase can read up to 59 seconds before the password.
let PURCHASE_TIME_ROUNDING_MS: EpochMs = 60_000

private func hasPurchaseForCardPassword(_ db: SQLiteConnection, _ password: CardPassword, _ validity: StoredPasswordValidity) throws -> Bool {
  let row = try db.first(
    """
    SELECT EXISTS (
           SELECT 1 FROM transactions
           WHERE kind = 'card' AND currency = ? AND amount_minor = ?
             AND julianday(occurred_at) BETWEEN julianday(?) AND julianday(?)
         ) AS found
    """,
    password.currency,
    password.amountMinor,
    try jsToISOString(validity.issuedAt.map { $0 - PURCHASE_TIME_ROUNDING_MS }),
    try jsToISOString(validity.expiresAt)
  )
  return row?.bool("found") ?? false
}

public func reparseUnrecognizedSms(_ db: SQLiteConnection, _ parse: SmsParser = parseCardTransactionSms) throws {
  try db.write {
    let unrecognized = try db.rows("SELECT s.id, s.body \(UNRECOGNIZED_SMS)")
    for sms in unrecognized {
      let body = sms.string("body")
      if let transaction = try parse(body) {
        try recordCardPurchase(db, sms.int("id"), transaction)
      } else if let transfer = parseTransferSms(body) {
        try recordSmsTransfer(db, sms.int("id"), transfer)
      }
    }
    try deleteCardPasswordsWithPurchase(db)
  }
}

public func deleteUnrecognizedSms(_ db: SQLiteConnection, _ smsId: Int) throws {
  try db.write {
    _ = try db.run(
      "DELETE FROM sms_messages WHERE id = ? AND NOT EXISTS (SELECT 1 FROM transactions WHERE sms_id = ?)",
      smsId,
      smsId
    )
  }
}

public func findSmsIdByBody(_ db: SQLiteConnection, _ body: String) throws -> Int? {
  try db.first("SELECT id FROM sms_messages WHERE body = ?", body.jsTrimmed)?.int("id")
}

// A purchase you logged from its payment password is completed by its purchase SMS, however late that comes.
private func recordCardPurchase(_ db: SQLiteConnection, _ smsId: Int, _ purchase: CardTransaction) throws {
  guard let loggedFromPassword = try findPurchaseLoggedFromPassword(db, purchase) else {
    return try insertTransaction(db, smsId, purchase)
  }

  try db.run(
    """
    UPDATE transactions
         SET sms_id = ?, bank = ?, card_last4 = ?, occurred_at = ?, merchant = ?, merchant_country = ?,
             reference_no = ?, approval_code = ?
         WHERE id = ?
    """,
    smsId,
    purchase.bank.rawValue,
    purchase.cardLast4,
    purchase.occurredAt,
    purchase.merchant,
    purchase.merchantCountry,
    purchase.referenceNo,
    purchase.approvalCode,
    loggedFromPassword.id
  )
  // Only after the transaction points at the purchase SMS, or deleting the password SMS would cascade to it.
  try db.run("DELETE FROM sms_messages WHERE id = ?", loggedFromPassword.passwordSmsId)
}

private func findPurchaseLoggedFromPassword(_ db: SQLiteConnection, _ purchase: CardTransaction) throws -> (id: Int, passwordSmsId: Int)? {
  let candidates = try db.rows(
    """
    SELECT t.id, t.sms_id AS passwordSmsId, s.body, s.received_at AS receivedAt
         FROM transactions t JOIN sms_messages s ON s.id = t.sms_id
         WHERE t.kind = 'card' AND t.approval_code IS NULL AND t.currency = ? AND t.amount_minor = ?
         ORDER BY t.occurred_at, t.id
    """,
    purchase.currency,
    purchase.amountMinor
  )
  let purchasedAt = parseInstant(purchase.occurredAt)
  let match = candidates.first { candidate in
    let body = candidate.string("body")
    if parseCardPasswordSms(body) == nil { return false }
    let validity = passwordValidity(body, receivedAtText: candidate.string("receivedAt"))
    guard let purchasedAt, let issuedAt = validity.issuedAt, let expiresAt = validity.expiresAt else { return false }
    return purchasedAt >= issuedAt - PURCHASE_TIME_ROUNDING_MS && purchasedAt <= expiresAt
  }
  return match.map { (id: $0.int("id"), passwordSmsId: $0.int("passwordSmsId")) }
}

private func insertTransaction(_ db: SQLiteConnection, _ smsId: Int, _ t: CardTransaction) throws {
  try db.run(
    """
    INSERT INTO transactions (
           sms_id, kind, bank, card_last4, occurred_at, currency, amount_minor, merchant,
           merchant_country, reference_no, approval_code
         ) VALUES (?, 'card', ?, ?, ?, ?, ?, ?, ?, ?, ?)
    """,
    smsId,
    t.bank.rawValue,
    t.cardLast4,
    t.occurredAt,
    t.currency,
    t.amountMinor,
    t.merchant,
    t.merchantCountry,
    t.referenceNo,
    t.approvalCode
  )
}
