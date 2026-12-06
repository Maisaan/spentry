import SpentryCore
import SwiftUI

/// Under the month total once tapped: what you paid against what was really yours.
struct HouseholdMonthBreakdown: View {
  let month: Month
  let paidMinor: Int

  @Environment(AppSession.self) private var session
  @State private var query = DatabaseQuery<HouseholdMonthEntries?> { _ in nil }

  var body: some View {
    VStack(spacing: 0) {
      if let entries = query.value.flatMap({ $0 }) {
        rows(entries)
      }
    }
    .task(id: month) { [month] in
      await query.observe(session.database) { try loadHouseholdMonthEntries($0, month: month) }
    }
  }

  private func rows(_ entries: HouseholdMonthEntries) -> some View {
    let breakdown = monthBreakdown(
      paidMinor, entries.monthEntries, entries.allEntries, me: entries.me, rates: ConversionSettings.shared.rates
    )
    let rows: [(label: String, amountMinor: Int)] = [
      ("You paid", breakdown.paidMinor),
      ("Your share", breakdown.myShareMinor),
      ("Owed to you", breakdown.owedToMeMinor),
      ("You owe", breakdown.iOweMinor),
    ]
    return VStack(spacing: 0) {
      ForEach(Array(rows.enumerated()), id: \.element.label) { index, row in
        HStack {
          Text(row.label)
            .appFont(size: 15)
            .foregroundStyle(Colors.secondaryLabel)
            .frame(maxWidth: .infinity, alignment: .leading)
          Text("\(homeCurrency) \(formatAmount(row.amountMinor))")
            .appFont(size: 15)
            .monospacedDigit()
            .foregroundStyle(Colors.label)
        }
        .padding(.trailing, 14)
        .frame(minHeight: 40)
        .overlay(alignment: .top) {
          if index > 0 { Hairline() }
        }
      }
    }
    .padding(.leading, 14)
    .background(Colors.groupedFill, in: RoundedRectangle(cornerRadius: 12))
    .padding(.top, 12)
  }
}

struct HouseholdMonthEntries: Sendable {
  var me: String
  var monthEntries: [SplitEntry]
  var allEntries: [SplitEntry]
}

private func loadHouseholdMonthEntries(_ db: SQLiteConnection, month: Month) throws -> HouseholdMonthEntries? {
  guard let household = try getHousehold(db), let activatedAt = household.activatedAt, !activatedAt.isEmpty else { return nil }
  let splitEntry = { (entry: HouseholdEntry) in SplitEntry(memberId: entry.memberId, currency: entry.currency, split: entry.split) }
  return HouseholdMonthEntries(
    me: household.myMemberId,
    monthEntries: try listHouseholdEntries(db, month: month).map(splitEntry),
    allEntries: try listHouseholdEntries(db).map(splitEntry)
  )
}
