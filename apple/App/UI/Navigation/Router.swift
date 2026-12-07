import Observation
import SpentryCore
import SwiftUI

enum Route: Hashable, Sendable {
  case review
  case setup
  case captureLog
  case settings
  case category(CategoryId, month: Month, source: Source?)
  case lending
  case household
}

enum Sheet: Identifiable, Sendable {
  case add(slip: TransferSlip?)
  case transaction(id: Int)
  case chooseCategory(transactionId: Int)
  case chooseCategoryForMany(transactionIds: [Int], current: CategoryId?, includesCardPurchases: Bool)
  case addRepayment(lendingId: Int)
  case householdCreate
  case householdJoin
  case householdRatio
  case householdHelp(HouseholdHelpTopic)

  var id: String {
    switch self {
    case .add: "add"
    case .transaction(let id): "transaction-\(id)"
    case .chooseCategory(let transactionId): "choose-category-\(transactionId)"
    case .chooseCategoryForMany: "choose-category-for-many"
    case .addRepayment(let lendingId): "add-repayment-\(lendingId)"
    case .householdCreate: "household-create"
    case .householdJoin: "household-join"
    case .householdRatio: "household-ratio"
    case .householdHelp(let topic): "household-help-\(topic.rawValue)"
    }
  }

  /// Add opens at full height; every other sheet fits its content.
  var fitsContent: Bool {
    if case .add = self { false } else { true }
  }
}

@Observable
@MainActor
final class Router {
  var path: [Route] = []
  var sheets: [Sheet] = []

  func push(_ route: Route) {
    path.append(route)
  }

  func present(_ sheet: Sheet) {
    sheets.append(sheet)
  }

  func sheetBinding(at level: Int) -> Binding<Sheet?> {
    Binding(
      get: { level < self.sheets.count ? self.sheets[level] : nil },
      set: { sheet in
        if let sheet {
          if level < self.sheets.count { self.sheets[level] = sheet } else { self.sheets.append(sheet) }
        } else if level < self.sheets.count {
          self.sheets.removeSubrange(level...)
        }
      }
    )
  }
}
