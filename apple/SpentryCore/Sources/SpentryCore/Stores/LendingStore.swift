import Foundation

public struct Repayment: Equatable, Sendable, Identifiable, Decodable {
  public var id: Int
  public var repaidAt: String
  public var amountMinor: Int

  public init(id: Int, repaidAt: String, amountMinor: Int) {
    self.id = id
    self.repaidAt = repaidAt
    self.amountMinor = amountMinor
  }
}

public func markAsLent(_ db: SQLiteConnection, _ transactionId: Int) throws {
  try db.write {
    let transaction = try db.first("SELECT is_self_transfer AS isSelfTransfer FROM transactions WHERE id = ?", transactionId)
    guard let transaction else { throw SpentryError("That transaction no longer exists.") }
    if transaction.bool("isSelfTransfer") { throw SpentryError("A self transfer can’t be marked as lent.") }
    try db.run("INSERT INTO lendings (transaction_id) VALUES (?) ON CONFLICT DO NOTHING", transactionId)
  }
}

/// Its repayments go with it.
public func unmarkLent(_ db: SQLiteConnection, _ transactionId: Int) throws {
  try db.write {
    _ = try db.run("DELETE FROM lendings WHERE transaction_id = ?", transactionId)
  }
}

public struct RepaymentEntry: Equatable, Sendable {
  public var amountMinor: Int
  public var repaidAt: EpochMs

  public init(amountMinor: Int, repaidAt: EpochMs) {
    self.amountMinor = amountMinor
    self.repaidAt = repaidAt
  }
}

public func addRepayment(_ db: SQLiteConnection, _ lendingId: Int, _ entry: RepaymentEntry) throws {
  try db.write {
    let lending = try db.first(
      """
      SELECT t.currency,
                    t.amount_minor - COALESCE((SELECT SUM(amount_minor) FROM lending_repayments WHERE lending_id = l.transaction_id), 0)
                      AS owedMinor
             FROM lendings l JOIN transactions t ON t.id = l.transaction_id
             WHERE l.transaction_id = ?
      """,
      lendingId
    )
    guard let lending else { throw SpentryError("That lending no longer exists.") }
    let owedMinor = lending.int("owedMinor")
    if entry.amountMinor > owedMinor {
      let owed = formatMoney(CurrencyTotal(currency: lending.string("currency"), amountMinor: max(0, owedMinor)))
      throw SpentryError("That’s more than the \(owed) still owed.")
    }
    try db.run(
      "INSERT INTO lending_repayments (lending_id, repaid_at, amount_minor) VALUES (?, ?, ?)",
      lendingId,
      maldivesIsoTimestamp(try validInstant(entry.repaidAt)),
      entry.amountMinor
    )
  }
}

public func deleteRepayment(_ db: SQLiteConnection, _ repaymentId: Int) throws {
  try db.write {
    _ = try db.run("DELETE FROM lending_repayments WHERE id = ?", repaymentId)
  }
}

public func listRepayments(_ db: SQLiteConnection, _ lendingId: Int) throws -> [Repayment] {
  try db.rows(
    Repayment.self,
    """
    SELECT id, repaid_at AS repaidAt, amount_minor AS amountMinor
         FROM lending_repayments WHERE lending_id = ? ORDER BY repaid_at, id
    """,
    lendingId
  )
}
