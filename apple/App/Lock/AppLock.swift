import Observation
import SpentryCore
import UIKit
import os

/// Locks Spentry behind Face ID or the passcode when the setting is on, driven by the app's activity.
@Observable
@MainActor
final class AppLock {
  private(set) var state: LockState

  /// Called right after every change of what the lock window shows.
  @ObservationIgnored var onModeChange: ((LockScreenMode) -> Void)?
  @ObservationIgnored private let keyValueStore: KeyValueStore
  @ObservationIgnored private var isRequirementUnread: Bool
  @ObservationIgnored private var reportedActivity: AppActivity?
  @ObservationIgnored private var activityObservers: [any NSObjectProtocol] = []

  var mode: LockScreenMode { lockScreenMode(state) }
  var isLocked: Bool { state.isLocked }

  init(keyValueStore: KeyValueStore, activity: AppActivity) {
    self.keyValueStore = keyValueStore
    let requirement = Self.readRequirement(keyValueStore)
    isRequirementUnread = requirement == nil
    // Fail closed: settings that can't be read lock the app until they can.
    state = initialLockState(isRequired: requirement ?? true, activity: activity)
  }

  func watchAppActivity() {
    let notifications: [Notification.Name] = [
      UIApplication.didBecomeActiveNotification,
      UIApplication.willResignActiveNotification,
      UIApplication.didEnterBackgroundNotification,
      UIApplication.willEnterForegroundNotification,
    ]
    activityObservers = notifications.map { name in
      NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
        MainActor.assumeIsolated {
          self?.reportActivityIfChanged(appActivity(after: name, applicationState: UIApplication.shared.applicationState))
        }
      }
    }
    reportActivity(currentAppActivity())
  }

  func unlock() {
    if canPromptForUnlock(state) { promptForUnlock() }
  }

  func startRequiringFaceId() async throws -> DeviceOwnerConfirmation {
    let confirmation = await confirmDeviceOwner("Confirm to lock Spentry")
    if confirmation == .confirmed {
      try setFaceIdRequired(true, in: keyValueStore)
      isRequirementUnread = false
      dispatch(.requirementChanged(isRequired: true))
    }
    return confirmation
  }

  func stopRequiringFaceId() throws {
    try setFaceIdRequired(false, in: keyValueStore)
    isRequirementUnread = false
    dispatch(.requirementChanged(isRequired: false))
  }

  private func dispatch(_ event: LockEvent) {
    let previousMode = mode
    state = lockReducer(state, event)
    if mode != previousMode { onModeChange?(mode) }
    if shouldAutoPromptForUnlock(state) { promptForUnlock() }
  }

  private func promptForUnlock() {
    dispatch(.authenticationStarted)
    Task {
      let confirmation = await confirmDeviceOwner("Unlock Spentry")
      dispatch(.authenticationFinished(didUnlock: confirmation != .denied))
    }
  }

  // React Native's AppState only reported a change when the app's state really changed.
  private func reportActivityIfChanged(_ activity: AppActivity) {
    if activity != reportedActivity { reportActivity(activity) }
  }

  private func reportActivity(_ activity: AppActivity) {
    reportedActivity = activity
    if activity == .active { retryUnreadRequirement() }
    dispatch(.activityChanged(activity))
  }

  private func retryUnreadRequirement() {
    guard isRequirementUnread, let isRequired = Self.readRequirement(keyValueStore) else { return }
    isRequirementUnread = false
    if !isRequired { dispatch(.requirementChanged(isRequired: false)) }
  }

  private static func readRequirement(_ keyValueStore: KeyValueStore) -> Bool? {
    do {
      return try isFaceIdRequired(in: keyValueStore)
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

/// What React Native's AppState reported for each notification (RCTAppState.mm): the two "will" notifications arrive
/// before `applicationState` changes, so they name the state the app is entering.
func appActivity(after notification: Notification.Name, applicationState: UIApplication.State) -> AppActivity {
  switch notification {
  case UIApplication.willResignActiveNotification: .inactive
  case UIApplication.willEnterForegroundNotification: .background
  default: appActivity(applicationState)
  }
}

private func appActivity(_ applicationState: UIApplication.State) -> AppActivity {
  switch applicationState {
  case .active: .active
  case .background: .background
  case .inactive: .inactive
  @unknown default: .inactive
  }
}
