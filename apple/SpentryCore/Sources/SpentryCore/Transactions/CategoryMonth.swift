import Foundation

/// One category's spending in a month, leaving out lendings and self transfers, from one source or all of them.
public struct CategoryMonth: Equatable, Sendable {
  /// Every source with spending in the category, cash last.
  public var sources: [Source]
  /// The selected source, or nil for all when it has no spending in the category.
  public var source: Source?
  public var transactions: [StoredTransaction]
  public var totalMinor: Int
  /// The category's share of the month's spending from the same source, as a whole percentage.
  public var sharePercent: Int
}

public func categoryMonth(
  _ category: CategoryId, monthTransactions: [StoredTransaction], selectedSource: Source?, rates: ConversionRates
) -> CategoryMonth {
  let inCategory = monthTransactions.filter { $0.category == category && $0.lending == nil && !$0.isSelfTransfer }
  let sources = uniqueSources(inCategory).sorted { cashLast($0, $1) < 0 }
  let source = sources.first { $0 == selectedSource }
  let fromSource = { (transaction: StoredTransaction) in source == nil || sourceOf(transaction) == source }
  let shown = inCategory.filter(fromSource)
  let categoryTotal = homeCurrencyTotal(shown, rates: rates)
  let monthTotal = homeCurrencyTotal(spendingOf(monthTransactions.filter(fromSource)), rates: rates)
  let share = monthTotal > 0 ? Int((Double(categoryTotal) / Double(monthTotal) * 100).roundedHalfUp()) : 0
  return CategoryMonth(sources: sources, source: source, transactions: shown, totalMinor: categoryTotal, sharePercent: share)
}

private func uniqueSources(_ transactions: [StoredTransaction]) -> [Source] {
  var seen: Set<Source> = []
  return transactions.map(sourceOf).filter { seen.insert($0).inserted }
}

private func cashLast(_ a: Source, _ b: Source) -> Int {
  if a == .Cash || b == .Cash { return a == .Cash ? 1 : -1 }
  switch a.rawValue.compare(b.rawValue, locale: Locale(identifier: "en")) {
  case .orderedAscending: return -1
  case .orderedSame: return 0
  case .orderedDescending: return 1
  }
}
