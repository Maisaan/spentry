import SpentryCore
import SwiftUI

struct HouseholdRatioScreen: View {
  @Environment(AppSession.self) private var session
  @State private var household = DatabaseQuery { try getHousehold($0) }

  // The task sits on a stack that is always there: SwiftUI never starts one on the empty loading state.
  var body: some View {
    VStack(spacing: 0) { content }
      .task { await household.observe(session.database) }
  }

  @ViewBuilder
  private var content: some View {
    switch household.state {
    case .loading:
      EmptyView()
    case .error(let message):
      SheetMessage(message)
    case .ready(nil):
      SheetMessage("You’re not in a household.")
    case .ready(let household?):
      RatioForm(household: household)
    }
  }
}

private struct RatioForm: View {
  let household: Household

  @Environment(AppSession.self) private var session
  @Environment(Router.self) private var router
  @State private var texts: [String: String]
  @State private var isSaving = false

  init(household: Household) {
    self.household = household
    let members = household.members.filter(\.isActive)
    _texts = State(
      initialValue: Dictionary(
        members.map { ($0.memberId, formatPercent(household.ratio[$0.memberId] ?? 0)) },
        uniquingKeysWith: { _, last in last }
      )
    )
  }

  private var members: [HouseholdMember] { household.members.filter(\.isActive) }
  private var parsed: [(memberId: String, basisPoints: Int?)] {
    members.map { ($0.memberId, parsePercent(texts[$0.memberId] ?? "")) }
  }
  private var total: Int { parsed.reduce(0) { $0 + ($1.basisPoints ?? 0) } }
  private var isValid: Bool { parsed.allSatisfy { $0.basisPoints != nil } && total == fullRatio }
  private var canSave: Bool { household.isHead && isValid && !isSaving }

  var body: some View {
    VStack(spacing: 0) {
      SheetTopBar(title: "Split") {
        GlassButton(household.isHead ? "Cancel" : "Done") { router.back() }
      } trailing: {
        if household.isHead {
          GlassButton("Save", prominent: true, isDisabled: !canSave, action: save)
        }
      }
      SheetGroup {
        ForEach(members, id: \.memberId) { member in
          SheetField {
            Text(label(for: member)).sheetLabelStyle()
            percentField(member)
            Text("%").sheetUnitStyle()
          }
        }
      }
      SheetFootnote(footnote, isError: household.isHead && !isValid)
    }
    .sheetPadding()
  }

  @ViewBuilder
  private func percentField(_ member: HouseholdMember) -> some View {
    if household.isHead {
      FormTextField(text: binding(for: member.memberId), selectsAllOnFocus: true)
        .keyboardType(.decimalPad)
        .sheetInputStyle()
    } else {
      Text(texts[member.memberId] ?? "").sheetInputStyle()
    }
  }

  private func label(for member: HouseholdMember) -> String {
    if member.memberId == household.myMemberId { return "You" }
    return member.displayName.isEmpty ? "Member" : member.displayName
  }

  private var footnote: String {
    if !household.isHead { return "Only the head of the household changes the split." }
    if isValid { return "Applies to expenses shared from now on. Ones already shared keep their split." }
    return "Adds up to \(formatPercent(total))%. It has to be 100%."
  }

  private func binding(for memberId: String) -> Binding<String> {
    Binding(get: { texts[memberId] ?? "" }, set: { texts[memberId] = $0 })
  }

  private func save() {
    guard canSave else { return }
    isSaving = true
    let ratio = Dictionary(parsed.map { ($0.memberId, $0.basisPoints ?? 0) }, uniquingKeysWith: { _, last in last })
    Task {
      defer { isSaving = false }
      do {
        try await session.database.run { try saveRatio($0, ratio) }
        router.back()
      } catch {
        showAlert("Couldn’t save the split", describeError(error))
      }
    }
  }
}
