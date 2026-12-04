export const BACKGROUND_GRACE_MS = 60_000;

export type AppActivity = 'active' | 'inactive' | 'background';

export type LockState = {
  isRequired: boolean;
  activity: AppActivity;
  isLocked: boolean;
  isAutoPromptPending: boolean;
  isAuthenticating: boolean;
  backgroundedAt: number | null;
};

export type LockEvent =
  | { type: 'activityChanged'; activity: AppActivity; at: number }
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
    backgroundedAt: null,
  };
}

function outlastedGrace(backgroundedAt: number, now: number) {
  const awayMs = now - backgroundedAt;
  // A negative gap means the clock was set back while away, so the gap can't be trusted.
  return awayMs >= BACKGROUND_GRACE_MS || awayMs < 0;
}

function changeActivity(state: LockState, activity: AppActivity, at: number): LockState {
  if (activity === 'background') {
    return {
      ...state,
      activity,
      backgroundedAt: state.backgroundedAt ?? at,
      isAutoPromptPending: state.isLocked || state.isAutoPromptPending,
    };
  }
  if (activity === 'inactive' || state.backgroundedAt === null) return { ...state, activity };

  const locksNow = state.isRequired && !state.isLocked && outlastedGrace(state.backgroundedAt, at);
  return {
    ...state,
    activity,
    backgroundedAt: null,
    isLocked: state.isLocked || locksNow,
    isAutoPromptPending: state.isAutoPromptPending || locksNow,
  };
}

export function lockReducer(state: LockState, event: LockEvent): LockState {
  switch (event.type) {
    case 'activityChanged':
      return changeActivity(state, event.activity, event.at);
    case 'authenticationStarted':
      return { ...state, isAuthenticating: true, isAutoPromptPending: false };
    case 'authenticationFinished':
      return { ...state, isAuthenticating: false, isLocked: state.isLocked && !event.didUnlock };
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
