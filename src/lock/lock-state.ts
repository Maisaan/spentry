export type AppActivity = 'active' | 'inactive' | 'background';

export type LockState = {
  isRequired: boolean;
  activity: AppActivity;
  isLocked: boolean;
  isAutoPromptPending: boolean;
  isAuthenticating: boolean;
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
  };
}

function changeActivity(state: LockState, activity: AppActivity): LockState {
  if (activity === 'background' && state.isRequired) {
    return { ...state, activity, isLocked: true, isAutoPromptPending: true };
  }
  return { ...state, activity };
}

function finishAuthentication(state: LockState, didUnlock: boolean): LockState {
  // A success that resolves after the app left must not open it while it is away.
  const unlocks = didUnlock && state.activity !== 'background';
  return { ...state, isAuthenticating: false, isLocked: state.isLocked && !unlocks };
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
        ? { ...state, isRequired: true }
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
  if (state.isRequired && state.activity !== 'active') return 'privacyCover';
  return 'hidden';
}
