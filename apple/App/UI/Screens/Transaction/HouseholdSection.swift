import SpentryCore
import SwiftUI

private struct HouseholdSectionData: Sendable {
  let household: Household
  let state: TransactionHouseholdState
}

/// The household switches for one of your transactions, shown only while you're in an active household.
struct HouseholdSection: View {
  let transaction: TransactionDetail

  @Environment(AppSession.self) private var session
  @State private var query = DatabaseQuery<HouseholdSectionData?> { _ in nil }

  // The task sits on a stack that is always there: SwiftUI never starts one on a view with nothing in it.
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      if let data = query.value ?? nil, !transaction.isSelfTransfer {
        section(household: data.household, state: data.state)
      }
    }
    .task(id: transaction.id) {
      let id = transaction.id
      await query.observe(session.database) { db in
        let household = try getHousehold(db)
        let state = try transactionHouseholdState(db, id)
        guard let household, let state else { return nil }
        return HouseholdSectionData(household: household, state: state)
      }
    }
  }

  private func section(household: Household, state: TransactionHouseholdState) -> some View {
    let entry = state.entry
    let id = transaction.id
    return VStack(alignment: .leading, spacing: 0) {
      Text(household.name)
        .appFont(size: 13, weight: .semibold)
        .foregroundStyle(Colors.secondaryLabel)
        .padding(.top, 20)
        .padding(.bottom, 8)
        .padding(.leading, 4)

      DetailGroup {
        DetailField(spacing: 10) {
          HouseholdLabel(text: "Visible to household")
          NativeSwitch(label: "Visible to household", value: state.isVisible) { isOn in
            change { try setHouseholdVisibility($0, id, isOn) }
          }
        }
        if let entry, transaction.lending == nil {
          SwitchRow(label: "Shared", value: entry.split != nil) { isOn in
            change { try setShared($0, id, isOn) }
          }
        }
        if let entry, let split = entry.split {
          ShareRows(entry: entry, split: split, household: household, change: change)
        }
      }

      SheetFootnote(footnote(entry: entry, isVisible: state.isVisible))
    }
  }

  private func footnote(entry: HouseholdEntry?, isVisible: Bool) -> String {
    if entry?.split != nil { return "Split by the ratio set when you shared it. Turn on Paid once someone pays you back." }
    return isVisible ? "Everyone in the household sees this as yours. Turn on Shared to split it." : "Only you can see this."
  }

  private func change(_ write: @escaping @Sendable (SQLiteConnection) throws -> Void) {
    let database = session.database
    Task {
      do {
        try await database.run(write)
      } catch {
        showAlert("Couldn’t change it", describeError(error))
      }
    }
  }
}

private struct ShareRows: View {
  let entry: HouseholdEntry
  let split: Split
  let household: Household
  let change: (@escaping @Sendable (SQLiteConnection) throws -> Void) -> Void

  // The JSON keeps shares in member id order (splits are computed over sorted ids), which is the order JS showed.
  private var memberIds: [String] {
    split.shares.keys.sorted { $0.utf16.lexicographicallyPrecedes($1.utf16) }
  }

  var body: some View {
    ForEach(memberIds, id: \.self) { memberId in
      DetailField(hasDivider: true, spacing: 10) {
        HouseholdLabel(text: "\(nameOf(memberId)) · \(formatAmount(split.shares[memberId] ?? 0))")
        if memberId == entry.memberId {
          ShareValue(text: "Your share")
        } else {
          HStack(spacing: 8) {
            ShareValue(text: "Paid")
            NativeSwitch(label: "\(nameOf(memberId)) paid", value: split.paid.contains(memberId)) { isOn in
              let recordName = entry.recordName
              change { try setSharePaid($0, recordName, memberId, isOn) }
            }
          }
        }
      }
    }
  }

  private func nameOf(_ memberId: String) -> String {
    if memberId == household.myMemberId { return "You" }
    let name = household.members.first { $0.memberId == memberId }?.displayName ?? ""
    return name.isEmpty ? "Member" : name
  }
}

private struct HouseholdLabel: View {
  let text: String

  var body: some View {
    Text(text)
      .appFont(size: 16)
      .monospacedDigit()
      .foregroundStyle(Colors.secondaryLabel)
      .frame(maxWidth: .infinity, alignment: .leading)
  }
}

private struct ShareValue: View {
  let text: String

  var body: some View {
    Text(text).appFont(size: 15).foregroundStyle(Colors.secondaryLabel)
  }
}
