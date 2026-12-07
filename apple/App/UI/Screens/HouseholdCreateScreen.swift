import SpentryCore
import SwiftUI

struct HouseholdCreateScreen: View {
  @Environment(HouseholdController.self) private var controller
  @Environment(\.dismiss) private var dismiss
  @State private var name = "Home"
  @State private var myName = ""
  @State private var isCreating = false

  private var canCreate: Bool { name.trimmingCharacters(in: .whitespacesAndNewlines) != "" && myName.trimmingCharacters(in: .whitespacesAndNewlines) != "" && !isCreating }

  var body: some View {
    VStack(spacing: 0) {
      SheetTopBar(title: "New Household") {
        GlassButton("Cancel") { dismiss() }
      } trailing: {
        GlassButton("Create", prominent: true, isDisabled: !canCreate, action: create)
      }
      SheetGroup {
        SheetField {
          Text("Name").sheetLabelStyle()
          FormTextField(text: $name, selectsAllOnFocus: true)
            .textInputAutocapitalization(.words)
            .submitLabel(.next)
            .sheetInputStyle()
        }
        SheetField {
          Text("Your name").sheetLabelStyle()
          FormTextField(text: $myName, placeholder: "As others see you", autoFocus: true)
            .textInputAutocapitalization(.words)
            .submitLabel(.done)
            .onSubmit(create)
            .sheetInputStyle()
        }
      }
      SheetFootnote(
        "The household lives in your iCloud, end-to-end encrypted. You’re its head: you invite people and set how shared expenses split. Invite them from Settings once it’s made."
      )
    }
    .sheetPadding()
    .interactiveDismissDisabled(isCreating)
  }

  private func create() {
    guard canCreate else { return }
    isCreating = true
    Task {
      defer { isCreating = false }
      do {
        try await controller.create(name: name, myDisplayName: myName)
        dismiss()
      } catch {
        showAlert("Couldn’t create the household", error.localizedDescription)
      }
    }
  }
}
