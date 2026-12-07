import Foundation

public enum SpendingGroupId: Hashable, Sendable, RawRepresentable {
  case category(CategoryId)
  case lending

  public init?(rawValue: String) {
    if rawValue == "lending" {
      self = .lending
    } else if let category = CategoryId(rawValue: rawValue) {
      self = .category(category)
    } else {
      return nil
    }
  }

  public var rawValue: String {
    switch self {
    case .category(let category): category.rawValue
    case .lending: "lending"
    }
  }
}

public struct SpendingGroup: Equatable, Sendable, Identifiable {
  public let id: SpendingGroupId
  public let label: String
  /// An `IconsaxIconName` raw value.
  public let icon: String
  public let lightColor: String
  public let darkColor: String
}

extension SpendingGroup {
  init(_ category: Category) {
    self.init(id: .category(category.id), label: category.label, icon: category.icon, lightColor: category.lightColor, darkColor: category.darkColor)
  }
}

private let lendingGroup = SpendingGroup(id: .lending, label: "Lending", icon: "moneySend", lightColor: "#008772", darkColor: "#00a38c")

public func spendingGroupById(_ id: SpendingGroupId) -> SpendingGroup {
  switch id {
  case .lending: lendingGroup
  case .category(let category): SpendingGroup(categoryById(category))
  }
}

public struct Spending: CurrencyAmount, Equatable, Hashable, Sendable {
  public var group: SpendingGroupId
  public var currency: String
  public var amountMinor: Int
}

/// What `spendingOf` reads from a transaction.
public protocol SpendingSource: CurrencyAmount {
  var category: CategoryId { get }
  var lending: Lending? { get }
  var isSelfTransfer: Bool { get }
}

extension StoredTransaction: SpendingSource {}

// A lending counts for what is still owed, so a repayment reverses it in the month it was lent.
public func spendingOf(_ transactions: [some SpendingSource]) -> [Spending] {
  transactions.flatMap { transaction -> [Spending] in
    if transaction.isSelfTransfer { return [] }
    if let lending = transaction.lending {
      return lending.owedMinor > 0 ? [Spending(group: .lending, currency: transaction.currency, amountMinor: lending.owedMinor)] : []
    }
    return [Spending(group: .category(transaction.category), currency: transaction.currency, amountMinor: transaction.amountMinor)]
  }
}

public struct GroupTotal: Equatable, Hashable, Sendable {
  public var group: SpendingGroupId
  public var amountMinor: Int
}

/// Spending per group in the home currency, largest first; currencies without a rate are left out.
public func homeCurrencyTotalsByGroup(_ spending: [Spending], rates: ConversionRates) -> [GroupTotal] {
  var totals: [GroupTotal] = []
  for entry in spending {
    guard let homeAmountMinor = toHomeCurrency(entry, rates: rates) else { continue }
    if let index = totals.firstIndex(where: { $0.group == entry.group }) {
      totals[index].amountMinor += homeAmountMinor
    } else {
      totals.append(GroupTotal(group: entry.group, amountMinor: homeAmountMinor))
    }
  }
  // Swift's sort is stable, so equal totals keep the order their groups first appeared in.
  return totals.sorted { $0.amountMinor > $1.amountMinor }
}

/// A part's share of a whole as a whole percentage, with a sliver above zero shown as "<1%" rather than "0%".
public func formatShare(_ partMinor: Int, of wholeMinor: Int) -> String {
  guard wholeMinor > 0, partMinor > 0 else { return "0%" }
  let percent = Double(partMinor) / Double(wholeMinor) * 100
  return percent < 1 ? "<1%" : "\(Int(percent.roundedHalfUp()))%"
}
