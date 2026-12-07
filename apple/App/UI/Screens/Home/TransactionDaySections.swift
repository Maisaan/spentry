import SpentryCore
import SwiftUI

/// Day sections of transaction rows for a `LazyVStack`. Headers scroll away with their rows rather than sticking,
/// since a sticky header would sit behind the navigation bar, out of sight.
struct TransactionDaySections: View {
  let sections: [DaySection]
  let today: LocalDate

  var body: some View {
    ForEach(sections) { section in
      Section {
        ForEach(Array(section.data.enumerated()), id: \.element.id) { index, transaction in
          if index > 0 { RowSeparator() }
          TransactionRow(transaction: transaction)
        }
      } header: {
        DaySectionHeader(section: section, today: today)
      }
    }
  }
}
