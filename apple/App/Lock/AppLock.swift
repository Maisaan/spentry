import Observation
import SpentryCore
import UIKit
import os

@Observable
@MainActor
final class AppLock {
  private(set) var state: LockState

  /// Called right after every change of what the lock window shows.
  @ObservationIgnored var onModeChange: ((LockScreenMode) -> Void)?
  private let settings: SettingsStore
  @ObservationIgnored private var isRequirementUnread: Bool
  @ObservationIgnored private var reportedActivity: AppActivity?

  var mode: LockScreenMode { state.screenMode }
  var isLocked: Bool { state.isLocked }

  init(settings: SettingsStore, activity: AppActivity) {
    self.settings = settings
    let requirement = Self.readRequirement(settings)
    isRequirementUnread = requirement == nil
    // Fail closed: settings that can't be read lock the app until they can.
    state = LockState(isRequired: requirement ?? true, activity: activity)
  }

  func sceneDidBecomeActive() { reportActivityIfChanged(.active) }
  func sceneWillResignActive() { reportActivityIfChanged(.inactive) }
  func sceneDidEnterBackground() { reportActivityIfChanged(.background) }

  func unlock() {
    if state.canPromptForUnlock { promptForUnlock() }
  }

  func startRequiringFaceId() async throws -> DeviceOwnerConfirmation {
    let confirmation = await confirmDeviceOwner("Confirm to lock Spentry")
    if confirmation == .confirmed {
      try settings.update { $0.requiresFaceId = true }
      isRequirementUnread = false
      dispatch(.requirementChanged(isRequired: true))
    }
    return confirmation
  }

  func stopRequiringFaceId() throws {
    try settings.update { $0.requiresFaceId = false }
    isRequirementUnread = false
    dispatch(.requirementChanged(isRequired: false))
  }

  private func dispatch(_ event: LockEvent) {
    let previousMode = mode
    state.handle(event)
    if mode != previousMode { onModeChange?(mode) }
    if state.shouldAutoPromptForUnlock { promptForUnlock() }
  }

  private func promptForUnlock() {
    dispatch(.authenticationStarted)
    Task {
      let confirmation = await confirmDeviceOwner("Unlock Spentry")
      dispatch(.authenticationFinished(didUnlock: confirmation != .denied))
    }
  }

  // Repeating an unchanged activity would clear the closing-prompt state and flash the privacy cover.
  private func reportActivityIfChanged(_ activity: AppActivity) {
    if activity != reportedActivity { reportActivity(activity) }
  }

  private func reportActivity(_ activity: AppActivity) {
    reportedActivity = activity
    if activity == .active { retryUnreadRequirement() }
    dispatch(.activityChanged(activity))
  }

  private func retryUnreadRequirement() {
    guard isRequirementUnread, let isRequired = Self.readRequirement(settings) else { return }
    isRequirementUnread = false
    if !isRequired { dispatch(.requirementChanged(isRequired: false)) }
  }

  private static func readRequirement(_ settings: SettingsStore) -> Bool? {
    do {
      return try settings.load().requiresFaceId
    } catch {
      Logger(subsystem: "com.maisaan.spentry", category: "AppLock")
        .error("Couldn't read the Face ID setting: \(error, privacy: .public)")
      return nil
    }
  }
}

@MainActor
func currentAppActivity() -> AppActivity {
  appActivity(UIApplication.shared.applicationState)
}

private func appActivity(_ applicationState: UIApplication.State) -> AppActivity {
  switch applicationState {
  case .active: .active
  case .background: .background
  case .inactive: .inactive
  @unknown default: .inactive
  }
}
