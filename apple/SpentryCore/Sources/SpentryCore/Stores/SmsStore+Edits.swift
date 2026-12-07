import Foundation

public struct CashEntry: Equatable, Sendable {
  public var merchant: String
  public var currency: String
  public var amountMinor: Int
  public var category: CategoryId
  public var occurredAt: EpochMs

  public init(merchant: String, currency: String, amountMinor: Int, category: CategoryId, occurredAt: EpochMs) {
    self.merchant = merchant
    self.currency = currency
    self.amountMinor = amountMinor
    self.category = category
    self.occurredAt = occurredAt
  }
}

public func addCashTransaction(_ db: SQLiteConnection, _ entry: CashEntry) throws {
  try db.write {
    try db.run(
      """
      INSERT INTO transactions (kind, occurred_at, currency, amount_minor, merchant, category)
             VALUES ('cash', ?, ?, ?, ?, ?)
      """,
      maldivesIsoTimestamp(entry.occurredAt),
      entry.currency,
      entry.amountMinor,
      entry.merchant,
      entry.category.rawValue
    )
  }
}

public func lastCashCategoryFor(_ db: SQLiteConnection, _ merchant: String) throws -> CategoryId? {
  let row = try db.first(
    """
    SELECT category FROM transactions
         WHERE kind = 'cash' AND merchant = ? COLLATE NOCASE AND category IS NOT NULL
         ORDER BY occurred_at DESC LIMIT 1
    """,
    merchant.trimmingCharacters(in: .whitespacesAndNewlines)
  )
  return row.flatMap { CategoryId(rawValue: $0.string("category")) }
}

public func listUsedCurrencies(_ db: SQLiteConnection) throws -> [String] {
  try db.rows("SELECT currency FROM transactions GROUP BY currency ORDER BY COUNT(*) DESC").map { $0.string("currency") }
}

public struct TransactionEdit: Equatable, Sendable {
  public var merchant: String
  public var currency: String
  public var amountMinor: Int

  public init(merchant: String, currency: String, amountMinor: Int) {
    self.merchant = merchant
    self.currency = currency
    self.amountMinor = amountMinor
  }
}

/// A card purchase's new name renames that merchant everywhere, including future SMS;
/// other names and any amount change apply to that one transaction.
public func editTransaction(_ db: SQLiteConnection, _ transactionId: Int, _ edit: TransactionEdit) throws {
  try db.write {
    let row = try findTransactionKind(db, transactionId)
    try db.run("UPDATE transactions SET currency = ?, amount_minor = ? WHERE id = ?", edit.currency, edit.amountMinor, transactionId)
    if row.kind != .card {
      try db.run("UPDATE transactions SET merchant = ? WHERE id = ?", edit.merchant, transactionId)
      return
    }
    try updateMerchantProfile(db, row.merchant, .displayName(edit.merchant == row.merchant ? nil : edit.merchant))
  }
}

public func setTransactionCategory(_ db: SQLiteConnection, _ transactionId: Int, _ category: CategoryId) throws {
  try setTransactionsCategory(db, [transactionId], category)
}

/// Like a rename, a card purchase's category applies to every purchase from that merchant.
public func setTransactionsCategory(_ db: SQLiteConnection, _ transactionIds: [Int], _ category: CategoryId) throws {
  try db.write {
    for transactionId in transactionIds {
      let row = try findTransactionKind(db, transactionId)
      if row.kind == .card {
        try updateMerchantProfile(db, row.merchant, .category(category))
      } else {
        try db.run("UPDATE transactions SET category = ? WHERE id = ?", category.rawValue, transactionId)
      }
    }
  }
}

func findTransactionKind(_ db: SQLiteConnection, _ transactionId: Int) throws -> (kind: TransactionKind, merchant: String) {
  guard let row = try db.first("SELECT kind, merchant FROM transactions WHERE id = ?", transactionId) else {
    throw SpentryError("That transaction no longer exists.")
  }
  return (kind: try transactionKind(row, transactionId), merchant: row.string("merchant"))
}

private enum MerchantProfileChange {
  case displayName(String?)
  case category(CategoryId)
}

private func updateMerchantProfile(_ db: SQLiteConnection, _ merchantInSms: String, _ change: MerchantProfileChange) throws {
  let (column, value): (String, (any SQLParam)?) =
    switch change {
    case .displayName(let name): ("display_name", name)
    case .category(let category): ("category", category.rawValue)
    }
  try db.run("INSERT INTO merchant_profiles (merchant_in_sms) VALUES (?) ON CONFLICT DO NOTHING", merchantInSms)
  try db.run("UPDATE merchant_profiles SET \(column) = ? WHERE merchant_in_sms = ?", value, merchantInSms)
  try db.run("DELETE FROM merchant_profiles WHERE merchant_in_sms = ? AND display_name IS NULL AND category IS NULL", merchantInSms)
}

public func deleteTransaction(_ db: SQLiteConnection, _ transactionId: Int) throws {
  try deleteTransactions(db, [transactionId])
}

public func deleteTransactions(_ db: SQLiteConnection, _ transactionIds: [Int]) throws {
  try db.write {
    for transactionId in transactionIds {
      guard let row = try db.first("SELECT sms_id AS smsId FROM transactions WHERE id = ?", transactionId) else { continue }
      try db.run("DELETE FROM transactions WHERE id = ?", transactionId)
      // The SMS goes too, or the next launch's reparse would recreate the transaction from it.
      if let smsId = row.optionalInt("smsId") { try db.run("DELETE FROM sms_messages WHERE id = ?", smsId) }
    }
  }
}
