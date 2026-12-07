import SpentryCore
import SwiftUI

struct PrivacySection: View {
  @Environment(AppLock.self) private var appLock
  @State private var isConfirmingFaceId = false
  @State private var hasNoPasscode = false

  var body: some View {
    SettingsSection(
      title: "Privacy",
      footer: hasNoPasscode ? "This iPhone has no passcode. Set one in iOS Settings to lock Spentry." : nil,
      isFooterError: true
    ) {
      SettingsRow("Require Face ID", icon: .lock, iconColor: .gray) {
        Toggle(
          "Require Face ID",
          isOn: Binding(get: { appLock.state.isRequired }, set: { changeFaceIdRequirement($0) })
        )
        .labelsHidden()
        .disabled(isConfirmingFaceId)
      }
    }
  }

  private func changeFaceIdRequirement(_ isRequired: Bool) {
    hasNoPasscode = false
    guard isRequired else {
      saveSetting { try appLock.stopRequiringFaceId() }
      return
    }
    submit(isBusy: $isConfirmingFaceId, failureTitle: "Couldn’t save the setting") {
      hasNoPasscode = try await appLock.startRequiringFaceId() == .unprotected
    }
  }
}
