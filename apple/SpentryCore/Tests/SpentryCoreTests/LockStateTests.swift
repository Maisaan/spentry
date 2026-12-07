import Testing
@testable import SpentryCore

private func after(_ state: LockState, _ events: LockEvent...) -> LockState {
  after(state, events)
}

private func after(_ state: LockState, _ events: [LockEvent]) -> LockState {
  events.reduce(into: state) { $0.handle($1) }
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

private let unlocked = after(LockState(isRequired: true, activity: .active), promptSucceeds)

@Suite("cold start") struct LockColdStartTests {
  @Test("is locked and prompts once the app is active") func lockedAndPrompts() {
    let state = LockState(isRequired: true, activity: .active)
    #expect(state.screenMode == .locked)
    #expect(state.shouldAutoPromptForUnlock == true)
  }

  @Test("does not prompt while the app was started in the background") func noPromptInBackground() {
    let state = LockState(isRequired: true, activity: .background)
    #expect(state.shouldAutoPromptForUnlock == false)
    #expect(state.canPromptForUnlock == false)
    #expect(after(state, activity(.active)).shouldAutoPromptForUnlock == true)
  }

  @Test("stays open when Face ID is not required") func staysOpen() {
    let state = LockState(isRequired: false, activity: .active)
    #expect(state.screenMode == .hidden)
    #expect(state.shouldAutoPromptForUnlock == false)
  }
}

@Suite("unlock prompt") struct LockUnlockPromptTests {
  @Test("unlocks on success") func unlocksOnSuccess() {
    #expect(unlocked.screenMode == .hidden)
    #expect(unlocked.shouldAutoPromptForUnlock == false)
  }

  @Test("shows the app as soon as the prompt succeeds, before iOS reports the app active again") func showsAppImmediately() {
    let state = after(
      LockState(isRequired: true, activity: .active),
      .authenticationStarted,
      activity(.inactive),
      .authenticationFinished(didUnlock: true)
    )
    #expect(state.screenMode == .hidden)
    #expect(after(state, activity(.active), activity(.inactive)).screenMode == .privacyCover)
  }

  @Test("does not prompt again while one is in flight") func noPromptInFlight() {
    let state = after(LockState(isRequired: true, activity: .active), .authenticationStarted, activity(.active))
    #expect(state.shouldAutoPromptForUnlock == false)
    #expect(state.canPromptForUnlock == false)
  }

  @Test("stays locked after a cancel without prompting again, but allows a manual retry") func staysLockedAfterCancel() {
    let state = after(LockState(isRequired: true, activity: .active), promptIsCancelled)
    #expect(state.screenMode == .locked)
    #expect(state.shouldAutoPromptForUnlock == false)
    #expect(state.canPromptForUnlock == true)
  }

  @Test("prompts again when the app comes back after a cancel") func promptsAgainAfterCancel() {
    let state = after(LockState(isRequired: true, activity: .active), promptIsCancelled + [activity(.background), activity(.active)])
    #expect(state.shouldAutoPromptForUnlock == true)
  }

  @Test("stays locked when a success resolves after the app left") func staysLockedWhenAway() {
    let state = after(
      LockState(isRequired: true, activity: .active),
      .authenticationStarted,
      activity(.background),
      .authenticationFinished(didUnlock: true)
    )
    #expect(state.screenMode == .locked)
    #expect(after(state, activity(.active)).shouldAutoPromptForUnlock == true)
  }
}

@Suite("leaving the app") struct LockLeavingAppTests {
  @Test("covers the content while inactive without locking") func coversWhileInactive() {
    let state = after(unlocked, activity(.inactive))
    #expect(state.screenMode == .privacyCover)
    #expect(after(state, activity(.active)).screenMode == .hidden)
  }

  @Test("locks as soon as the app goes to the background") func locksInBackground() {
    let state = after(unlocked, activity(.inactive), activity(.background))
    #expect(state.screenMode == .locked)
    #expect(state.shouldAutoPromptForUnlock == false)
  }

  @Test("prompts when the app comes back") func promptsOnReturn() {
    let state = after(unlocked, activity(.background), activity(.active))
    #expect(state.screenMode == .locked)
    #expect(state.shouldAutoPromptForUnlock == true)
  }
}

@Suite("requirement") struct LockRequirementTests {
  @Test("never locks or covers when off") func neverLocksWhenOff() {
    let state = after(LockState(isRequired: false, activity: .active), activity(.background), activity(.active))
    #expect(state.screenMode == .hidden)
    #expect(after(state, activity(.inactive)).screenMode == .hidden)
  }

  @Test("unlocks when turned off") func unlocksWhenTurnedOff() {
    let state = after(LockState(isRequired: true, activity: .active), .requirementChanged(isRequired: false))
    #expect(state.screenMode == .hidden)
    #expect(state.shouldAutoPromptForUnlock == false)
  }

  @Test("stays unlocked when turned on from inside the app") func staysUnlockedWhenTurnedOn() {
    let state = after(LockState(isRequired: false, activity: .active), .requirementChanged(isRequired: true))
    #expect(state.screenMode == .hidden)
    #expect(after(state, activity(.inactive)).screenMode == .privacyCover)
  }

  @Test("does not cover the app while the prompt that turned it on is still closing") func noCoverWhilePromptCloses() {
    let state = after(LockState(isRequired: false, activity: .active), activity(.inactive), .requirementChanged(isRequired: true))
    #expect(state.screenMode == .hidden)
    #expect(after(state, activity(.active), activity(.inactive)).screenMode == .privacyCover)
  }
}
