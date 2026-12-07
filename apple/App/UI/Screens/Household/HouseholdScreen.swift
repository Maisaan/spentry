import SpentryCore
import SwiftUI

private let recentCount = 50

private struct LoadedHousehold: Sendable {
  let household: Household
  let entries: [HouseholdEntry]
}

struct HouseholdScreen: View {
  @Environment(AppSession.self) private var session
  @State private var query = DatabaseQuery { db -> LoadedHousehold? in
    let household = try getHousehold(db)
    let entries = try listHouseholdEntries(db)
    return household.map { LoadedHousehold(household: $0, entries: entries) }
  }

  var body: some View {
    content
      .navigationTitle("Household")
      .navigationBarTitleDisplayMode(.large)
      .task { await query.observe(session.database) }
  }

  @ViewBuilder
  private var content: some View {
    switch query.state {
    case .loading:
      Color.clear
    case .error(let message):
      MessageScroll {
        ScreenMessage(message, isError: true)
      }
    case .ready(nil):
      NoHousehold()
    case .ready(let loaded?):
      HouseholdEntries(household: loaded.household, entries: loaded.entries)
        .toolbar {
          ToolbarItem(placement: .topBarTrailing) {
            HouseholdMenu(household: loaded.household)
          }
        }
    }
  }
}

private struct MessageScroll<Content: View>: View {
  @ViewBuilder let content: Content

  var body: some View {
    ScrollView {
      VStack(spacing: 12) { content }
        .padding(.horizontal, 20)
        .padding(.top, 24)
    }
  }
}

private struct NoHousehold: View {
  @Environment(Router.self) private var router

  var body: some View {
    ScrollView {
      VStack(spacing: 0) {
        HouseholdAvatars()
        Text("Share spending at home")
          .appFont(size: 24, weight: .bold)
          .foregroundStyle(Colors.label)
          .padding(.top, 16)
        Text("With a partner or housemates, through iCloud.")
          .appFont(size: 15, lineHeight: 20)
          .foregroundStyle(Colors.secondaryLabel)
          .padding(.top, 6)
        VStack(spacing: 0) {
          HouseholdChoice(icon: .addCircle, title: "Create a household", detail: "Start one and invite people") {
            router.present(.householdCreate)
          }
          Hairline().padding(.leading, 58)
          HouseholdChoice(icon: .sms, title: "Join with an invite", detail: "Open the iCloud link you were sent") {
            router.present(.householdHelp(.joining))
          }
        }
        .background(Colors.groupedFill)
        .clipShape(.rect(cornerRadius: 26, style: .continuous))
        .padding(.top, 28)
        Button {
          router.present(.householdHelp(.howSharingWorks))
        } label: {
          HStack(spacing: 5) {
            IconsaxIcon(name: .infoCircle, size: 16, color: Colors.secondaryLabel)
            Text("How sharing works")
              .appFont(size: 14)
              .foregroundStyle(Colors.secondaryLabel)
          }
          .padding(.vertical, 10)
        }
        .buttonStyle(PressDimButtonStyle())
        .padding(.top, 10)
      }
      .multilineTextAlignment(.center)
      .padding(.horizontal, 20)
      .padding(.bottom, 48)
      .frame(maxWidth: .infinity)
    }
    .defaultScrollAnchor(.center, for: .alignment)
    .scrollBounceBehavior(.basedOnSize)
  }
}

private struct HouseholdChoice: View {
  let icon: IconsaxIconName
  let title: String
  let detail: String
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 14) {
        IconsaxIcon(name: icon, size: 30, color: Colors.accent)
        VStack(alignment: .leading, spacing: 2) {
          Text(title)
            .appFont(size: 16, weight: .semibold)
            .foregroundStyle(Colors.label)
          Text(detail)
            .appFont(size: 13)
            .foregroundStyle(Colors.secondaryLabel)
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        Chevron()
      }
      .padding(.horizontal, 14)
      .padding(.vertical, 14)
    }
    .buttonStyle(PressHighlightButtonStyle(pressed: Colors.fill))
  }
}

private struct HouseholdAvatars: View {
  private let diameter: CGFloat = 60

  var body: some View {
    HStack(spacing: -14) {
      IconsaxIcon(name: .user, size: 30, color: .white)
        .frame(width: diameter, height: diameter)
        .background(Colors.accent, in: .circle)
      Image(systemName: "plus")
        .font(.system(size: 22, weight: .light))
        .foregroundStyle(Colors.secondaryLabel)
        .frame(width: diameter, height: diameter)
        .background(Colors.groupedFill, in: .circle)
        .overlay(Circle().stroke(Colors.background, lineWidth: 3))
    }
    .accessibilityHidden(true)
  }
}

private enum EntrySection: String {
  case notSettled = "Not settled"
  case lent = "Lent"
  case recent = "Recent"
}

private struct HouseholdEntries: View {
  let household: Household
  let entries: [HouseholdEntry]

  var body: some View {
    let sections = [
      (EntrySection.notSettled, entries.filter { !unpaidShares($0).isEmpty }),
      (EntrySection.lent, entries.filter { entry in entry.lentRepaidMinor.map { $0 < entry.amountMinor } ?? false }),
      (EntrySection.recent, Array(entries.prefix(recentCount))),
    ].filter { !$0.1.isEmpty }
    let today = maldivesToday(nowMs())

    ScrollView {
      LazyVStack(spacing: 0) {
        HouseholdBalances(household: household, entries: entries)
        if sections.isEmpty {
          ScreenMessage(
            household.activatedAt.map { !$0.isEmpty } ?? false
              ? "Nothing here yet. Transactions you and others log from now on show up here."
              : "Waiting for someone to join. Invite people from the menu above."
          )
        }
        ForEach(sections, id: \.0) { section, rows in
          ListSectionTitle(title: section.rawValue)
          ForEach(Array(rows.enumerated()), id: \.offset) { index, entry in
            if index > 0 { RowSeparator() }
            HouseholdEntryRow(
              entry: entry,
              household: household,
              detail: entryDetail(entry, section: section, household: household, today: today)
            )
          }
        }
      }
      .padding(.bottom, 24)
    }
  }
}

private struct HouseholdBalances: View {
  let household: Household
  let entries: [HouseholdEntry]

  @Environment(HouseholdController.self) private var controller

  var body: some View {
    let lines = balanceLines
    VStack(alignment: .leading, spacing: 4) {
      if let problem = controller.problem, !problem.isEmpty {
        detailText("Household sync: \(problem)", color: Colors.destructive)
      }
      Text(household.name)
        .appFont(size: 15, weight: .semibold)
        .foregroundStyle(Colors.secondaryLabel)
      if lines.isEmpty {
        detailText("All shared expenses are settled.")
      } else {
        ForEach(lines, id: \.self) { line in
          Text(line)
            .appFont(size: 22, weight: .semibold)
            .monospacedDigit()
            .foregroundStyle(Colors.label)
        }
      }
      detailText("Each person marks their own shared expenses paid once they’re paid back.")
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, 20)
    .padding(.top, 4)
  }

  private var balanceLines: [String] {
    let splitEntries = entries.map { SplitEntry(memberId: $0.memberId, currency: $0.currency, split: $0.split) }
    return outstandingBalances(splitEntries, me: household.myMemberId).flatMap { balance -> [String] in
      let name = household.memberName(balance.memberId)
      var lines: [String] = []
      if balance.owedToMeMinor > 0 {
        lines.append("\(name) owes you \(formatMoney(CurrencyTotal(currency: balance.currency, amountMinor: balance.owedToMeMinor)))")
      }
      if balance.iOweMinor > 0 {
        lines.append("You owe \(name) \(formatMoney(CurrencyTotal(currency: balance.currency, amountMinor: balance.iOweMinor)))")
      }
      return lines
    }
  }

  private func detailText(_ text: String, color: Color = Colors.secondaryLabel) -> some View {
    Text(text)
      .appFont(size: 13, lineHeight: 18)
      .foregroundStyle(color)
      .padding(.top, 4)
  }
}

private struct HouseholdEntryRow: View {
  let entry: HouseholdEntry
  let household: Household
  let detail: String

  @Environment(Router.self) private var router

  var body: some View {
    if let transactionId = entry.transactionId {
      Button {
        router.present(.transaction(id: transactionId))
      } label: {
        content
      }
      .buttonStyle(PressHighlightButtonStyle(normal: Colors.background, pressed: Colors.groupedFill))
    } else {
      content.background(Colors.background)
    }
  }

  private var content: some View {
    HStack(spacing: 12) {
      CategoryIcon(category: CategoryId(rawValue: entry.category) ?? .other)
      VStack(alignment: .leading, spacing: 1) {
        Text(entry.title)
          .appFont(size: 16, weight: .medium)
          .foregroundStyle(Colors.label)
          .lineLimit(1)
        metaText(detail).lineLimit(1)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      VStack(alignment: .trailing, spacing: 1) {
        Text(formatMoney(CurrencyTotal(currency: entry.currency, amountMinor: entry.amountMinor)))
          .appFont(size: 16, weight: .medium)
          .monospacedDigit()
          .foregroundStyle(Colors.label)
        if let myShare = entry.split?.shares[household.myMemberId] {
          metaText("yours \(formatAmount(myShare))")
        }
      }
    }
    .padding(.horizontal, 20)
    .frame(height: 60)
    .accessibilityElement(children: .combine)
  }

  private func metaText(_ text: String) -> some View {
    Text(text)
      .appFont(size: 13)
      .foregroundStyle(Colors.secondaryLabel)
  }
}

private func unpaidShares(_ entry: HouseholdEntry) -> [(memberId: String, share: Int)] {
  guard let split = entry.split else { return [] }
  return split.shares.keys.sorted().compactMap { id in
    guard let share = split.shares[id], id != entry.memberId, share > 0, !split.paid.contains(id) else { return nil }
    return (id, share)
  }
}

private func entryDetail(_ entry: HouseholdEntry, section: EntrySection, household: Household, today: LocalDate) -> String {
  let who = entry.isMine ? "You" : entry.memberName
  let day = dayTitle(String(entry.occurredAt.prefix(10)), today: today)
  switch section {
  case .notSettled:
    let owing = unpaidShares(entry).map { id, share in
      let name = id == household.myMemberId ? "you" : household.memberName(id)
      return "\(name) \(formatAmount(share))"
    }
    return "\(who) paid · owed by \(owing.joined(separator: ", "))"
  case .lent:
    return "\(who) lent · \(formatAmount(entry.lentRepaidMinor ?? 0)) back · \(day)"
  case .recent:
    return "\(who) · \(day)\(entry.split != nil ? " · shared" : "")"
  }
}
