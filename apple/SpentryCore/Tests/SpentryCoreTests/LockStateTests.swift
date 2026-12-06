import Testing
@testable import SpentryCore

private func after(_ state: LockState, _ events: LockEvent...) -> LockState {
  after(state, events)
}

private func after(_ state: LockState, _ events: [LockEvent]) -> LockState {
  events.reduce(state, lockReducer)
}

private func activity(_ next: AppActivity) -> LockEvent {
  .activityChanged(next)
}

private let promptSucceeds: [LockEvent] = [
  .authenticationStarted,
  activity(.inactive),
  .authenticationFinished(didUnlock: true),
  activity(.active),
]

private let promptIsCancelled: [LockEvent] = [
  .authenticationStarted,
  activity(.inactive),
  .authenticationFinished(didUnlock: false),
  activity(.active),
]

private let unlocked = after(initialLockState(isRequired: true, activity: .active), promptSucceeds)

@Suite("cold start") struct LockColdStartTests {
  @Test("is locked and prompts once the app is active") func lockedAndPrompts() {
    let state = initialLockState(isRequired: true, activity: .active)
    #expect(lockScreenMode(state) == .locked)
    #expect(shouldAutoPromptForUnlock(state) == true)
  }

  @Test("does not prompt while the app was started in the background") func noPromptInBackground() {
    let state = initialLockState(isRequired: true, activity: .background)
    #expect(shouldAutoPromptForUnlock(state) == false)
    #expect(canPromptForUnlock(state) == false)
    #expect(shouldAutoPromptForUnlock(after(state, activity(.active))) == true)
  }

  @Test("stays open when Face ID is not required") func staysOpen() {
    let state = initialLockState(isRequired: false, activity: .active)
    #expect(lockScreenMode(state) == .hidden)
    #expect(shouldAutoPromptForUnlock(state) == false)
  }
}

@Suite("unlock prompt") struct LockUnlockPromptTests {
  @Test("unlocks on success") func unlocksOnSuccess() {
    #expect(lockScreenMode(unlocked) == .hidden)
    #expect(shouldAutoPromptForUnlock(unlocked) == false)
  }

  @Test("shows the app as soon as the prompt succeeds, before iOS reports the app active again") func showsAppImmediately() {
    let state = after(
      initialLockState(isRequired: true, activity: .active),
      .authenticationStarted,
      activity(.inactive),
      .authenticationFinished(didUnlock: true)
    )
    #expect(lockScreenMode(state) == .hidden)
    #expect(lockScreenMode(after(state, activity(.active), activity(.inactive))) == .privacyCover)
  }

  @Test("does not prompt again while one is in flight") func noPromptInFlight() {
    let state = after(initialLockState(isRequired: true, activity: .active), .authenticationStarted, activity(.active))
    #expect(shouldAutoPromptForUnlock(state) == false)
    #expect(canPromptForUnlock(state) == false)
  }

  @Test("stays locked after a cancel without prompting again, but allows a manual retry") func staysLockedAfterCancel() {
    let state = after(initialLockState(isRequired: true, activity: .active), promptIsCancelled)
    #expect(lockScreenMode(state) == .locked)
    #expect(shouldAutoPromptForUnlock(state) == false)
    #expect(canPromptForUnlock(state) == true)
  }

  @Test("prompts again when the app comes back after a cancel") func promptsAgainAfterCancel() {
    let state = after(initialLockState(isRequired: true, activity: .active), promptIsCancelled + [activity(.background), activity(.active)])
    #expect(shouldAutoPromptForUnlock(state) == true)
  }

  @Test("stays locked when a success resolves after the app left") func staysLockedWhenAway() {
    let state = after(
      initialLockState(isRequired: true, activity: .active),
      .authenticationStarted,
      activity(.background),
      .authenticationFinished(didUnlock: true)
    )
    #expect(lockScreenMode(state) == .locked)
    #expect(shouldAutoPromptForUnlock(after(state, activity(.active))) == true)
  }
}

@Suite("leaving the app") struct LockLeavingAppTests {
  @Test("covers the content while inactive without locking") func coversWhileInactive() {
    let state = after(unlocked, activity(.inactive))
    #expect(lockScreenMode(state) == .privacyCover)
    #expect(lockScreenMode(after(state, activity(.active))) == .hidden)
  }

  @Test("locks as soon as the app goes to the background") func locksInBackground() {
    let state = after(unlocked, activity(.inactive), activity(.background))
    #expect(lockScreenMode(state) == .locked)
    #expect(shouldAutoPromptForUnlock(state) == false)
  }

  @Test("prompts when the app comes back") func promptsOnReturn() {
    let state = after(unlocked, activity(.background), activity(.active))
    #expect(lockScreenMode(state) == .locked)
    #expect(shouldAutoPromptForUnlock(state) == true)
  }
}

@Suite("requirement") struct LockRequirementTests {
  @Test("never locks or covers when off") func neverLocksWhenOff() {
    let state = after(initialLockState(isRequired: false, activity: .active), activity(.background), activity(.active))
    #expect(lockScreenMode(state) == .hidden)
    #expect(lockScreenMode(after(state, activity(.inactive))) == .hidden)
  }

  @Test("unlocks when turned off") func unlocksWhenTurnedOff() {
    let state = after(initialLockState(isRequired: true, activity: .active), .requirementChanged(isRequired: false))
    #expect(lockScreenMode(state) == .hidden)
    #expect(shouldAutoPromptForUnlock(state) == false)
  }

  @Test("stays unlocked when turned on from inside the app") func staysUnlockedWhenTurnedOn() {
    let state = after(initialLockState(isRequired: false, activity: .active), .requirementChanged(isRequired: true))
    #expect(lockScreenMode(state) == .hidden)
    #expect(lockScreenMode(after(state, activity(.inactive))) == .privacyCover)
  }

  @Test("does not cover the app while the prompt that turned it on is still closing") func noCoverWhilePromptCloses() {
    let state = after(initialLockState(isRequired: false, activity: .active), activity(.inactive), .requirementChanged(isRequired: true))
    #expect(lockScreenMode(state) == .hidden)
    #expect(lockScreenMode(after(state, activity(.active), activity(.inactive))) == .privacyCover)
  }
}
