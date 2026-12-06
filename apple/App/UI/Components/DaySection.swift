import SpentryCore
import SwiftUI

/// The day's title and its spending totals above that day's rows. Opaque, so it can pin while the rows scroll under it.
struct DaySectionHeader: View {
  let section: DaySection
  let today: LocalDate

  var body: some View {
    HStack {
      Text(dayTitle(section.date, today: today))
      Spacer(minLength: 0)
      Text(section.totals.map(formatMoney).joined(separator: " · "))
    }
    .appFont(size: 13, weight: .semibold)
    .monospacedDigit()
    .foregroundStyle(Colors.secondaryLabel)
    .padding(.horizontal, 20)
    .padding(.top, 20)
    .padding(.bottom, 6)
    .background(Colors.background)
  }
}

/// The hairline between transaction rows, inset to start under the text rather than the icon.
struct RowSeparator: View {
  var body: some View {
    Hairline().padding(.leading, 66)
  }
}
