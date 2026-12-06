import Foundation
import Testing
@testable import SpentryCore

private let LENT_AT = parseInstant("2026-12-01T05:00:00Z")!
private let MIB_TRANSFER_SMS =
  "Fund Transfer from your account 90103***91000 for MVR 1.00 was processed on 01/12/2026 10:00:00. Ref. no. 123-456"

private func expectError(_ substring: String, sourceLocation: SourceLocation = #_sourceLocation, _ body: () throws -> Void) {
  let error = #expect(throws: (any Error).self, sourceLocation: sourceLocation) { try body() }
  #expect(error.map { describeError($0).contains(substring) } == true, "\(String(describing: error))", sourceLocation: sourceLocation)
}

@Suite struct LendingStoreTests {
  let db: SQLiteConnection
  let lendingId: Int

  init() throws {
    db = try SQLiteConnection.inMemory()
    try migrateDatabase(db)
    try addCashTransaction(db, CashEntry(merchant: "Ali", currency: "MVR", amountMinor: 50000, category: .transfers, occurredAt: LENT_AT))
    lendingId = try listTransactions(db)[0].id
  }

  private func lendingOf() throws -> Lending? { try listTransactions(db)[0].lending }

  @Test("leaves transactions unmarked by default") func unmarkedByDefault() throws {
    #expect(try lendingOf() == nil)
  }

  @Test("tracks what is still owed as repayments come in, oldest first") func tracksOwed() throws {
    try markAsLent(db, lendingId)
    #expect(try lendingOf() == Lending(repaidMinor: 0, owedMinor: 50000, lastRepaidAt: nil))

    try addRepayment(db, lendingId, RepaymentEntry(amountMinor: 5000, repaidAt: parseInstant("2026-12-03T09:00:00Z")!))
    try addRepayment(db, lendingId, RepaymentEntry(amountMinor: 15000, repaidAt: parseInstant("2026-12-02T09:00:00Z")!))

    #expect(try lendingOf() == Lending(repaidMinor: 20000, owedMinor: 30000, lastRepaidAt: "2026-12-03T14:00:00+05:00"))
    #expect(try listRepayments(db, lendingId).map(\.amountMinor) == [15000, 5000])
  }

  @Test("keeps counting the lending as spending") func keepsCountingAsSpending() throws {
    try markAsLent(db, lendingId)
    try addRepayment(db, lendingId, RepaymentEntry(amountMinor: 50000, repaidAt: LENT_AT))

    #expect(try listTransactions(db).map(\.amountMinor) == [50000])
  }

  @Test("refuses a repayment without a lending") func refusesWithoutLending() throws {
    expectError("no longer exists") { try addRepayment(db, lendingId, RepaymentEntry(amountMinor: 100, repaidAt: LENT_AT)) }
  }

  @Test("refuses a repayment larger than what is owed") func refusesOverpayment() throws {
    try markAsLent(db, lendingId)
    try addRepayment(db, lendingId, RepaymentEntry(amountMinor: 40000, repaidAt: LENT_AT))

    expectError("more than the 100.00 still owed") {
      try addRepayment(db, lendingId, RepaymentEntry(amountMinor: 10001, repaidAt: LENT_AT))
    }
  }

  @Test("refuses to make a self transfer a lending") func refusesSelfTransferLending() throws {
    try ingestSms(db, MIB_TRANSFER_SMS, LENT_AT)
    let transfer = try #require(try listTransactions(db).first { if case .transfer = $0.kind { true } else { false } })
    try setSelfTransfer(db, transfer.id, true)

    expectError("can’t be marked as lent") { try markAsLent(db, transfer.id) }
    #expect(!(try listTransactions(db, TransactionFilter(onlyLending: true)).map(\.id).contains(transfer.id)))
  }

  @Test("totals owed lendings per currency, so foreign lendings can be converted") func totalsPerCurrency() throws {
    try markAsLent(db, lendingId)
    try addCashTransaction(db, CashEntry(merchant: "Sam", currency: "USD", amountMinor: 10000, category: .other, occurredAt: LENT_AT))
    try markAsLent(db, try #require(try listTransactions(db).first { $0.merchant == "Sam" }).id)

    let owedLending = try loadTransactionsOverview(db).owedLending
    #expect(owedLending.count == 2)
    #expect(owedLending.owedTotals.count == 2)
    #expect(owedLending.owedTotals.contains(CurrencyTotal(currency: "MVR", amountMinor: 50000)))
    #expect(owedLending.owedTotals.contains(CurrencyTotal(currency: "USD", amountMinor: 10000)))
  }

  @Test("counts only lendings with money still owed") func countsOnlyOwed() throws {
    try markAsLent(db, lendingId)
    try addCashTransaction(db, CashEntry(merchant: "Hassan", currency: "MVR", amountMinor: 2000, category: .other, occurredAt: LENT_AT))
    let repaidId = try #require(try listTransactions(db).first { $0.merchant == "Hassan" }).id
    try markAsLent(db, repaidId)
    try addRepayment(db, repaidId, RepaymentEntry(amountMinor: 2000, repaidAt: LENT_AT))

    #expect(try loadTransactionsOverview(db).owedLending == OwedLending(count: 1, owedTotals: [CurrencyTotal(currency: "MVR", amountMinor: 50000)]))
    #expect(try listTransactions(db, TransactionFilter(onlyLending: true)).map(\.merchant) == ["Hassan", "Ali"])
  }

  @Test("deletes a single repayment") func deletesRepayment() throws {
    try markAsLent(db, lendingId)
    try addRepayment(db, lendingId, RepaymentEntry(amountMinor: 1000, repaidAt: LENT_AT))
    let repayment = try listRepayments(db, lendingId)[0]

    try deleteRepayment(db, repayment.id)

    #expect(try lendingOf()?.owedMinor == 50000)
  }

  @Test("drops the repayments when the lending is unmarked or its transaction deleted") func dropsRepayments() throws {
    try markAsLent(db, lendingId)
    try addRepayment(db, lendingId, RepaymentEntry(amountMinor: 1000, repaidAt: LENT_AT))
    try unmarkLent(db, lendingId)
    #expect(try lendingOf() == nil)
    #expect(try listRepayments(db, lendingId) == [])

    try markAsLent(db, lendingId)
    try addRepayment(db, lendingId, RepaymentEntry(amountMinor: 1000, repaidAt: LENT_AT))
    try deleteTransaction(db, lendingId)
    #expect(try db.first("SELECT 1 FROM lending_repayments") == nil)
  }
}
