import SwiftUI

enum HouseholdHelpTopic: String, Sendable {
  case howSharingWorks
  case joining

  var title: String {
    switch self {
    case .howSharingWorks: "How sharing works"
    case .joining: "Join a household"
    }
  }

  var points: [HouseholdHelpPoint] {
    switch self {
    case .howSharingWorks:
      [
        HouseholdHelpPoint(
          icon: .eye,
          title: "New spending is shared",
          detail: "Transactions you log after joining show up for the household as yours. Turn off “Visible to household” on any one to keep it to yourself."
        ),
        HouseholdHelpPoint(
          icon: .lock,
          title: "Your history stays private",
          detail: "Nothing from before you joined is shared."
        ),
        HouseholdHelpPoint(
          icon: .percentageCircle,
          title: "You choose what to split",
          detail: "Mark an expense shared and it splits by the household ratio. Each person marks their share paid once they pay it back."
        ),
        HouseholdHelpPoint(
          icon: .people,
          title: "Synced through iCloud",
          detail: "No Spentry account needed. Leave any time from the household menu."
        ),
      ]
    case .joining:
      [
        HouseholdHelpPoint(
          icon: .user,
          title: "Ask for an invite",
          detail: "The person who made the household sends it from Invite or Manage People in their household menu."
        ),
        HouseholdHelpPoint(
          icon: .sms,
          title: "Open the link on this iPhone",
          detail: "It opens Spentry, where you pick the name others see and join."
        ),
      ]
    }
  }
}

struct HouseholdHelpPoint: Hashable, Sendable {
  let icon: IconsaxIconName
  let title: String
  let detail: String
}

struct HouseholdHelpScreen: View {
  let topic: HouseholdHelpTopic

  @Environment(\.dismiss) private var dismiss

  var body: some View {
    VStack(spacing: 0) {
      SheetTopBar(title: topic.title) {
        Color.clear.frame(width: 44, height: 44)
      } trailing: {
        Button("Close", systemImage: "xmark") { dismiss() }
          .labelStyle(.iconOnly)
          .buttonStyle(.glass)
          .buttonBorderShape(.circle)
          .frame(width: 44, height: 44)
      }
      VStack(alignment: .leading, spacing: 22) {
        ForEach(topic.points, id: \.self) { point in
          HStack(alignment: .top, spacing: 16) {
            IconsaxIcon(name: point.icon, size: 28, color: Colors.accent)
            VStack(alignment: .leading, spacing: 2) {
              Text(point.title)
                .appFont(size: 16, weight: .semibold)
                .foregroundStyle(Colors.label)
              Text(point.detail)
                .appFont(size: 15, lineHeight: 20)
                .foregroundStyle(Colors.secondaryLabel)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
          }
          .accessibilityElement(children: .combine)
        }
      }
      .padding(.top, 24)
      .padding(.horizontal, 4)
    }
    .sheetPadding()
  }
}
