import SpentryCore
import SwiftUI
import os

struct HouseholdJoinScreen: View {
  @Environment(HouseholdController.self) private var controller
  @Environment(\.dismiss) private var dismiss
  @State private var myName = ""
  @State private var isJoining = false

  private var canJoin: Bool { myName.trimmingCharacters(in: .whitespacesAndNewlines) != "" && controller.invite != nil && !isJoining }

  var body: some View {
    if let invite = controller.invite {
      form(invite)
    } else {
      ScreenMessage("That invite is no longer waiting.")
    }
  }

  private func form(_ invite: HouseholdInvite) -> some View {
    VStack(spacing: 0) {
      SheetTopBar(title: "Join \(invite.householdName)") {
        GlassButton("Decline", action: decline)
      } trailing: {
        GlassButton("Join", prominent: true, isDisabled: !canJoin, action: join)
      }
      SheetGroup {
        SheetField {
          Text("Your name").sheetLabelStyle()
          FormTextField(text: $myName, placeholder: "As others see you", autoFocus: true)
            .textInputAutocapitalization(.words)
            .submitLabel(.done)
            .onSubmit(join)
            .sheetInputStyle()
        }
      }
      SheetFootnote(
        "\(invite.ownerName.map { $0.isEmpty ? "" : "\($0) invited you. " } ?? "")From now on, transactions you log are visible to the household as yours, unless you hide them. Anything older stays private, and you choose what to split."
      )
    }
    .sheetPadding()
    .interactiveDismissDisabled(isJoining)
  }

  private func join() {
    guard canJoin else { return }
    isJoining = true
    Task {
      defer { isJoining = false }
      do {
        try await controller.join(myDisplayName: myName)
        dismiss()
      } catch {
        showAlert("Couldn’t join", error.localizedDescription)
      }
    }
  }

  // The Expo app closed the sheet whether or not discarding the invite worked, without saying.
  private func decline() {
    Task {
      do {
        try await controller.declineInvite()
      } catch {
        Logger(subsystem: "com.maisaan.spentry", category: "Household")
          .error("Couldn't discard the invite: \(error, privacy: .public)")
      }
      dismiss()
    }
  }
}
