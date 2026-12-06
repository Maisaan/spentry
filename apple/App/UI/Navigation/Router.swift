import Observation
import SpentryCore
import SwiftUI

/// Screens pushed onto the navigation stack. Category params stay as the strings a link carries; the screen
/// checks them the way the Expo screen did.
enum Route: Hashable, Sendable {
  case review
  case setup
  case captureLog
  case settings
  case category(id: String, month: String?, source: String?)
  case lending
  case household
}

enum Sheet: Identifiable, Equatable, Sendable {
  case add(slip: SlipDraft?)
  case transaction(id: Int)
  case chooseCategory(transactionId: Int)
  case addRepayment(lendingId: Int)
  case householdCreate
  case householdJoin
  case householdRatio

  var id: String {
    switch self {
    case .add: "add"
    case .transaction(let id): "transaction-\(id)"
    case .chooseCategory(let transactionId): "choose-category-\(transactionId)"
    case .addRepayment(let lendingId): "add-repayment-\(lendingId)"
    case .householdCreate: "household-create"
    case .householdJoin: "household-join"
    case .householdRatio: "household-ratio"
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

  /// expo-router's `router.back()`: closes the top sheet, or pops a screen when no sheet is open.
  func back() {
    if !sheets.isEmpty {
      sheets.removeLast()
    } else if !path.isEmpty {
      path.removeLast()
    }
  }

  func popToHome() {
    sheets = []
    path = []
  }

  /// Follows a `spentry://` or `com.maisaan.spentry://` link; does nothing when it names no screen.
  func open(_ url: URL) {
    switch deepLinkDestination(url) {
    case .home: popToHome()
    case .route(let route): push(route)
    case .sheet(let sheet): present(sheet)
    case nil: break
    }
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
