import Foundation

public enum SpendingGroupId: Hashable, Sendable, RawRepresentable, Codable {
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
  /// The iconsax bulk icon's name in the Expo app (`src/components/iconsax-bulk-paths.ts`).
  public let icon: String
  public let lightColor: String
  public let darkColor: String

  public init(id: SpendingGroupId, label: String, icon: String, lightColor: String, darkColor: String) {
    self.id = id
    self.label = label
    self.icon = icon
    self.lightColor = lightColor
    self.darkColor = darkColor
  }

  public init(_ category: Category) {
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

  public init(group: SpendingGroupId, currency: String, amountMinor: Int) {
    self.group = group
    self.currency = currency
    self.amountMinor = amountMinor
  }
}

/// What `Pick<StoredTransaction, 'category' | 'currency' | 'amountMinor' | 'lending' | 'isSelfTransfer'>` gives `spendingOf`.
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

  public init(group: SpendingGroupId, amountMinor: Int) {
    self.group = group
    self.amountMinor = amountMinor
  }
}

/// Spending per group in the home currency, largest first; currencies without a rate are left out.
public func homeCurrencyTotalsByGroup(_ spending: [Spending], rates: ConversionRates) -> [GroupTotal] {
  var groups: [SpendingGroupId] = []
  var totals: [SpendingGroupId: Int] = [:]
  for entry in spending {
    guard let homeAmountMinor = toHomeCurrency(entry, rates: rates) else { continue }
    if totals[entry.group] == nil { groups.append(entry.group) }
    totals[entry.group, default: 0] += homeAmountMinor
  }
  // Equal totals keep the order their groups first appeared in, as JS's stable sort does.
  return groups.enumerated()
    .map { (order: $0.offset, total: GroupTotal(group: $0.element, amountMinor: totals[$0.element]!)) }
    .sorted { $0.total.amountMinor != $1.total.amountMinor ? $0.total.amountMinor > $1.total.amountMinor : $0.order < $1.order }
    .map(\.total)
}
