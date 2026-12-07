import SpentryCore
import SwiftUI

/// The day’s title and its spending totals above that day’s rows; while picking, a button that picks the whole day.
struct DaySectionHeader: View {
  let section: DaySection
  let today: LocalDate

  @Environment(\.transactionSelection) private var selection

  var body: some View {
    HStack {
      Text(dayTitle(section.date, today: today))
      Spacer(minLength: 0)
      if let selection, selection.isActive {
        pickDayButton(selection)
      } else {
        Text(section.totals.map(formatMoney).joined(separator: " · "))
      }
    }
    .appFont(size: 13, weight: .semibold)
    .monospacedDigit()
    .foregroundStyle(Colors.secondaryLabel)
    .padding(.horizontal, 20)
    .padding(.top, 20)
    .padding(.bottom, 6)
    .background(Colors.background)
  }

  private func pickDayButton(_ selection: TransactionSelection) -> some View {
    let ids = section.data.map(\.id)
    let isDayPicked = selection.containsAll(ids)
    return Button(isDayPicked ? "Deselect" : "Select") {
      if isDayPicked { selection.deselect(ids) } else { selection.select(ids) }
    }
    .buttonStyle(PressDimButtonStyle())
    .foregroundStyle(Colors.tint)
    .accessibilityLabel(isDayPicked ? "Deselect \(dayTitle(section.date, today: today))" : "Select \(dayTitle(section.date, today: today))")
  }
}

/// The hairline between transaction rows, inset to start under the text rather than the icon.
struct RowSeparator: View {
  @Environment(\.transactionSelection) private var selection

  var body: some View {
    let isPicking = selection?.isActive ?? false
    Hairline().padding(.leading, isPicking ? 66 + pickMarkWidth + 12 : 66)
  }
}
