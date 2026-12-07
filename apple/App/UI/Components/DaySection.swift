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
        DayTotals(totals: section.totals)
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

/// Each currency's day total beside its code, split by thin vertical rules.
private struct DayTotals: View {
  let totals: [CurrencyTotal]

  @Environment(\.displayScale) private var displayScale

  var body: some View {
    HStack(spacing: 8) {
      ForEach(Array(totals.enumerated()), id: \.element.currency) { index, total in
        if index > 0 {
          Colors.separator.frame(width: 1 / displayScale, height: 12)
        }
        HStack(alignment: .firstTextBaseline, spacing: 3) {
          Text(total.currency)
            .appFont(size: 10, weight: .semibold)
            .tracking(0.4)
            .foregroundStyle(Colors.tertiaryLabel)
          Text(formatAmount(total.amountMinor))
            .foregroundStyle(Colors.label)
        }
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(totals.map { "\(formatAmount($0.amountMinor)) \($0.currency)" }.joined(separator: ", "))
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
