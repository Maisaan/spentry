import Observation
import SwiftUI

/// The rows picked on the home screen. A long press starts picking; the list reads this to show checkmarks.
@Observable
@MainActor
final class TransactionSelection {
  private(set) var isActive = false
  private(set) var ids: Set<Int> = []

  func begin() {
    isActive = true
  }

  func end() {
    isActive = false
    ids = []
  }

  func toggle(_ id: Int) {
    if ids.contains(id) { ids.remove(id) } else { ids.insert(id) }
  }

  func contains(_ id: Int) -> Bool {
    ids.contains(id)
  }

  func containsAll(_ ids: some Sequence<Int>) -> Bool {
    ids.allSatisfy(self.ids.contains)
  }

  func select(_ ids: some Sequence<Int>) {
    self.ids.formUnion(ids)
  }

  func deselect(_ ids: some Sequence<Int>) {
    self.ids.subtract(ids)
  }
}

extension EnvironmentValues {
  /// Set only where rows can be picked, so lists elsewhere keep their plain rows.
  @Entry var transactionSelection: TransactionSelection?
}
