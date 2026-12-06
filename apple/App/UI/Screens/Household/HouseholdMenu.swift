import SpentryCore
import SwiftUI

/// The Household screen's toolbar menu: your name, the split, inviting people (head only), and leaving.
struct HouseholdMenu: View {
  let household: Household

  @Environment(AppSession.self) private var session
  @Environment(HouseholdController.self) private var controller
  @Environment(Router.self) private var router

  private var myName: String {
    household.members.first { $0.memberId == household.myMemberId }?.displayName ?? ""
  }

  var body: some View {
    Menu {
      Button(action: renameMe) {
        menuLabel("Your Name", subtitle: myName, icon: .profileCircle)
      }
      Button {
        router.present(.householdRatio)
      } label: {
        menuLabel("Split", subtitle: describeRatio(household), icon: .percentageCircle)
      }
      if household.isHead {
        Button(action: manageMembers) {
          menuLabel("Invite or Manage People", icon: .userAdd)
        }
      }
      Button(role: .destructive, action: confirmLeave) {
        menuLabel(
          household.isHead ? "Delete Household" : "Leave Household",
          icon: household.isHead ? .trash : .logout
        )
      }
    } label: {
      Image(ToolbarIcon.more)
    }
    .accessibilityLabel("Manage household")
  }

  private func menuLabel(_ title: String, subtitle: String = "", icon: ToolbarIcon) -> some View {
    Label {
      Text(title)
      if !subtitle.isEmpty { Text(subtitle) }
    } icon: {
      Image(icon)
    }
  }

  private func renameMe() {
    let myName = myName
    let database = session.database
    showTextPrompt("Your Name", "How others in the household see you.", defaultValue: myName) { name in
      guard name.jsTrimmed != myName else { return }
      Task {
        do {
          try await database.run { try setMyDisplayName($0, name) }
        } catch {
          showAlert("Couldn’t save your name", describeError(error))
        }
      }
    }
  }

  private func manageMembers() {
    Task {
      do {
        try await controller.manageMembers()
      } catch {
        showAlert("Couldn’t open sharing", describeError(error))
      }
    }
  }

  private func confirmLeave() {
    let isHead = household.isHead
    showAlert(
      isHead ? "Delete the household?" : "Leave the household?",
      isHead
        ? "It ends for everyone, and what they shared disappears from their phones. Your own transactions stay here."
        : "What others shared disappears from this phone. Your own transactions stay here.",
      buttons: [
        AlertButton(title: "Cancel", style: .cancel),
        AlertButton(title: isHead ? "Delete" : "Leave", style: .destructive) { [controller] in
          Task {
            do {
              try await controller.leave()
            } catch {
              showAlert("Couldn’t leave", describeError(error))
            }
          }
        },
      ]
    )
  }
}
