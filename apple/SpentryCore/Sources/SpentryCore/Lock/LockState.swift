import Foundation

public enum AppActivity: Sendable {
  case active
  case inactive
  case background
}

public enum LockEvent: Equatable, Sendable {
  case activityChanged(AppActivity)
  case authenticationStarted
  case authenticationFinished(didUnlock: Bool)
  case requirementChanged(isRequired: Bool)
}

public enum LockScreenMode: Sendable {
  case hidden
  case privacyCover
  case locked
}

public struct LockState: Equatable, Sendable {
  public private(set) var isRequired: Bool
  public private(set) var isLocked: Bool
  public private(set) var isAuthenticating = false
  public private(set) var activity: AppActivity
  private var isAutoPromptPending: Bool
  private var isOwnerPromptClosing = false

  public init(isRequired: Bool, activity: AppActivity) {
    self.isRequired = isRequired
    self.activity = activity
    isLocked = isRequired
    isAutoPromptPending = isRequired
  }

  public mutating func handle(_ event: LockEvent) {
    switch event {
    case .activityChanged(let activity):
      changeActivity(to: activity)
    case .authenticationStarted:
      isAuthenticating = true
      isAutoPromptPending = false
    case .authenticationFinished(let didUnlock):
      finishAuthentication(didUnlock: didUnlock)
    case .requirementChanged(true):
      isRequired = true
      isOwnerPromptClosing = isBehindClosingPrompt
    case .requirementChanged(false):
      isRequired = false
      isLocked = false
      isAutoPromptPending = false
    }
  }

  public var canPromptForUnlock: Bool {
    // iOS can start the app in the background to log a bank SMS, and a Face ID prompt fails there.
    isLocked && !isAuthenticating && activity == .active
  }

  public var shouldAutoPromptForUnlock: Bool {
    isAutoPromptPending && canPromptForUnlock
  }

  public var screenMode: LockScreenMode {
    if isLocked { return .locked }
    if isRequired && activity != .active && !isOwnerPromptClosing { return .privacyCover }
    return .hidden
  }

  // iOS resolves the Face ID prompt first and only reports the app active once its sheet has animated away.
  private var isBehindClosingPrompt: Bool {
    activity == .inactive
  }

  private mutating func changeActivity(to newActivity: AppActivity) {
    activity = newActivity
    isOwnerPromptClosing = false
    if newActivity == .background && isRequired {
      isLocked = true
      isAutoPromptPending = true
    }
  }

  private mutating func finishAuthentication(didUnlock: Bool) {
    // A success that resolves after the app left must not open it while it is away.
    let unlocks = didUnlock && activity != .background
    isOwnerPromptClosing = unlocks && isBehindClosingPrompt
    isAuthenticating = false
    isLocked = isLocked && !unlocks
  }
}
