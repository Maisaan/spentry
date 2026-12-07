import SpentryCore
import SwiftUI

/// The Household screen's toolbar menu: your name, the split, inviting people (head only), and leaving.
struct HouseholdMenu: View {
  let household: Household

  @Environment(AppSession.self) private var session
  @Environment(HouseholdController.self) private var controller
  @Environment(Router.self) private var router
  @State private var isRenamingMe = false
  @State private var draftName = ""

  var body: some View {
    Menu {
      Button(action: renameMe) {
        menuLabel("Your Name", subtitle: household.myDisplayName, icon: .profileCircle)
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
    .alert("Your Name", isPresented: $isRenamingMe) {
      TextField("", text: $draftName)
      Button("Cancel", role: .cancel) {}
      Button("OK", action: saveMyName)
    } message: {
      Text("How others in the household see you.")
    }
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
    draftName = household.myDisplayName
    isRenamingMe = true
  }

  private func saveMyName() {
    let name = draftName
    guard name.trimmingCharacters(in: .whitespacesAndNewlines) != household.myDisplayName else { return }
    startWrite(session.database, failureTitle: "Couldn’t save your name") { try setMyDisplayName($0, name) }
  }

  private func manageMembers() {
    Task {
      do {
        try await controller.manageMembers()
      } catch {
        showAlert("Couldn’t open sharing", error.localizedDescription)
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
              showAlert("Couldn’t leave", error.localizedDescription)
            }
          }
        },
      ]
    )
  }
}
