export type AppActivity = 'active' | 'inactive' | 'background';

export type LockState = {
  isRequired: boolean;
  activity: AppActivity;
  isLocked: boolean;
  isAutoPromptPending: boolean;
  isAuthenticating: boolean;
  isOwnerPromptClosing: boolean;
};

export type LockEvent =
  | { type: 'activityChanged'; activity: AppActivity }
  | { type: 'authenticationStarted' }
  | { type: 'authenticationFinished'; didUnlock: boolean }
  | { type: 'requirementChanged'; isRequired: boolean };

export type LockScreenMode = 'hidden' | 'privacyCover' | 'locked';

export function initialLockState(isRequired: boolean, activity: AppActivity): LockState {
  return {
    isRequired,
    activity,
    isLocked: isRequired,
    isAutoPromptPending: isRequired,
    isAuthenticating: false,
    isOwnerPromptClosing: false,
  };
}

// iOS resolves the Face ID prompt first and only reports the app active once its sheet has animated away.
function isBehindClosingPrompt(state: LockState) {
  return state.activity === 'inactive';
}

function changeActivity(state: LockState, activity: AppActivity): LockState {
  if (activity === 'background' && state.isRequired) {
    return { ...state, activity, isLocked: true, isAutoPromptPending: true, isOwnerPromptClosing: false };
  }
  return { ...state, activity, isOwnerPromptClosing: false };
}

function finishAuthentication(state: LockState, didUnlock: boolean): LockState {
  // A success that resolves after the app left must not open it while it is away.
  const unlocks = didUnlock && state.activity !== 'background';
  return {
    ...state,
    isAuthenticating: false,
    isLocked: state.isLocked && !unlocks,
    isOwnerPromptClosing: unlocks && isBehindClosingPrompt(state),
  };
}

export function lockReducer(state: LockState, event: LockEvent): LockState {
  switch (event.type) {
    case 'activityChanged':
      return changeActivity(state, event.activity);
    case 'authenticationStarted':
      return { ...state, isAuthenticating: true, isAutoPromptPending: false };
    case 'authenticationFinished':
      return finishAuthentication(state, event.didUnlock);
    case 'requirementChanged':
      return event.isRequired
        ? { ...state, isRequired: true, isOwnerPromptClosing: isBehindClosingPrompt(state) }
        : { ...state, isRequired: false, isLocked: false, isAutoPromptPending: false };
  }
}

export function canPromptForUnlock(state: LockState) {
  // iOS can start the app in the background to log a bank SMS, and a Face ID prompt fails there.
  return state.isLocked && !state.isAuthenticating && state.activity === 'active';
}

export function shouldAutoPromptForUnlock(state: LockState) {
  return state.isAutoPromptPending && canPromptForUnlock(state);
}

export function lockScreenMode(state: LockState): LockScreenMode {
  if (state.isLocked) return 'locked';
  if (state.isRequired && state.activity !== 'active' && !state.isOwnerPromptClosing) return 'privacyCover';
  return 'hidden';
}
