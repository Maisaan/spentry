import Foundation

public enum AppActivity: String, Sendable {
  case active
  case inactive
  case background
}

public struct LockState: Equatable, Sendable {
  public var isRequired: Bool
  public var activity: AppActivity
  public var isLocked: Bool
  public var isAutoPromptPending: Bool
  public var isAuthenticating: Bool
  public var isOwnerPromptClosing: Bool

  public init(
    isRequired: Bool, activity: AppActivity, isLocked: Bool, isAutoPromptPending: Bool, isAuthenticating: Bool,
    isOwnerPromptClosing: Bool
  ) {
    self.isRequired = isRequired
    self.activity = activity
    self.isLocked = isLocked
    self.isAutoPromptPending = isAutoPromptPending
    self.isAuthenticating = isAuthenticating
    self.isOwnerPromptClosing = isOwnerPromptClosing
  }
}

public enum LockEvent: Equatable, Sendable {
  case activityChanged(AppActivity)
  case authenticationStarted
  case authenticationFinished(didUnlock: Bool)
  case requirementChanged(isRequired: Bool)
}

public enum LockScreenMode: String, Sendable {
  case hidden
  case privacyCover
  case locked
}

public func initialLockState(isRequired: Bool, activity: AppActivity) -> LockState {
  LockState(
    isRequired: isRequired,
    activity: activity,
    isLocked: isRequired,
    isAutoPromptPending: isRequired,
    isAuthenticating: false,
    isOwnerPromptClosing: false
  )
}

// iOS resolves the Face ID prompt first and only reports the app active once its sheet has animated away.
private func isBehindClosingPrompt(_ state: LockState) -> Bool {
  state.activity == .inactive
}

private func changeActivity(_ state: LockState, _ activity: AppActivity) -> LockState {
  var next = state
  next.activity = activity
  next.isOwnerPromptClosing = false
  if activity == .background && state.isRequired {
    next.isLocked = true
    next.isAutoPromptPending = true
  }
  return next
}

private func finishAuthentication(_ state: LockState, didUnlock: Bool) -> LockState {
  // A success that resolves after the app left must not open it while it is away.
  let unlocks = didUnlock && state.activity != .background
  var next = state
  next.isAuthenticating = false
  next.isLocked = state.isLocked && !unlocks
  next.isOwnerPromptClosing = unlocks && isBehindClosingPrompt(state)
  return next
}

public func lockReducer(_ state: LockState, _ event: LockEvent) -> LockState {
  var next = state
  switch event {
  case .activityChanged(let activity):
    return changeActivity(state, activity)
  case .authenticationStarted:
    next.isAuthenticating = true
    next.isAutoPromptPending = false
  case .authenticationFinished(let didUnlock):
    return finishAuthentication(state, didUnlock: didUnlock)
  case .requirementChanged(true):
    next.isRequired = true
    next.isOwnerPromptClosing = isBehindClosingPrompt(state)
  case .requirementChanged(false):
    next.isRequired = false
    next.isLocked = false
    next.isAutoPromptPending = false
  }
  return next
}

public func canPromptForUnlock(_ state: LockState) -> Bool {
  // iOS can start the app in the background to log a bank SMS, and a Face ID prompt fails there.
  state.isLocked && !state.isAuthenticating && state.activity == .active
}

public func shouldAutoPromptForUnlock(_ state: LockState) -> Bool {
  state.isAutoPromptPending && canPromptForUnlock(state)
}

public func lockScreenMode(_ state: LockState) -> LockScreenMode {
  if state.isLocked { return .locked }
  if state.isRequired && state.activity != .active && !state.isOwnerPromptClosing { return .privacyCover }
  return .hidden
}
