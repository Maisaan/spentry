import Foundation
import Testing
@testable import SpentryCore

private func transaction(_ id: Int, _ occurredAt: String, _ currency: String, _ amountMinor: Int, _ lending: Lending? = nil) -> StoredTransaction {
  StoredTransaction(
    id: id, occurredAt: occurredAt, currency: currency, amountMinor: amountMinor, merchant: "SHOP \(id)", category: .other,
    lending: lending, isSelfTransfer: false, hasSms: true, householdVisibility: nil, householdRecordName: nil,
    kind: .card(.init(bank: .BML, merchantInSms: "SHOP \(id)", cardLast4: "2207", approvalCode: "x"))
  )
}

@Suite("groupByDay") struct DaySectionsTests {
  @Test("groups by local day and totals each day per currency, foreign currencies before the home one")
  func groupsByLocalDay() {
    let sections = groupByDay([
      transaction(3, "2026-11-21T19:00:21+05:00", "MVR", 30000),
      transaction(2, "2026-11-21T08:00:00+05:00", "USD", 1799),
      transaction(1, "2026-11-17T11:57:00+05:00", "MVR", 24500),
    ])

    #expect(sections.map(\.date) == ["2026-11-21", "2026-11-17"])
    #expect(sections.map { $0.data.map(\.id) } == [[3, 2], [1]])
    #expect(sections.map(\.totals) == [
      [CurrencyTotal(currency: "USD", amountMinor: 1799), CurrencyTotal(currency: "MVR", amountMinor: 30000)],
      [CurrencyTotal(currency: "MVR", amountMinor: 24500)],
    ])
  }

  @Test("totals a lending for what is still owed")
  func totalsALendingForWhatIsOwed() {
    let partlyRepaid = Lending(repaidMinor: 600000, owedMinor: 400000, lastRepaidAt: nil)
    let sections = groupByDay([
      transaction(2, "2026-12-01T12:00:00+05:00", "MVR", 1000000, partlyRepaid),
      transaction(1, "2026-12-01T09:00:00+05:00", "MVR", 5000),
    ])

    #expect(sections[0].totals == [CurrencyTotal(currency: "MVR", amountMinor: 405000)])
  }
}
