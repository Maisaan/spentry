import Foundation

public struct DaySection: Equatable, Sendable, Identifiable {
  public var date: LocalDate
  public var totals: [CurrencyTotal]
  public var data: [StoredTransaction]

  public var id: String { date }

  public init(date: LocalDate, totals: [CurrencyTotal], data: [StoredTransaction]) {
    self.date = date
    self.totals = totals
    self.data = data
  }
}

/// Expects transactions newest first, as the store returns them.
public func groupByDay(_ transactions: [StoredTransaction]) -> [DaySection] {
  var sections: [DaySection] = []
  for transaction in transactions {
    let date = String(transaction.occurredAt.prefix(10))
    if sections.last?.date == date {
      sections[sections.count - 1].data.append(transaction)
    } else {
      sections.append(DaySection(date: date, totals: [], data: [transaction]))
    }
  }
  for index in sections.indices { sections[index].totals = totalsByCurrency(spendingOf(sections[index].data)) }
  return sections
}
