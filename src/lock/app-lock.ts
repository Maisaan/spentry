import { useSyncExternalStore } from 'react';
import { AppState } from 'react-native';

import { isFaceIdRequired, setFaceIdRequired } from '@/settings/face-id-requirement';

import { confirmDeviceOwner, type DeviceOwnerConfirmation } from './confirm-device-owner';
import {
  canPromptForUnlock,
  initialLockState,
  lockReducer,
  shouldAutoPromptForUnlock,
  type AppActivity,
  type LockEvent,
  type LockState,
} from './lock-state';

function activityOf(status: typeof AppState.currentState): AppActivity {
  return status === 'active' || status === 'background' ? status : 'inactive';
}

const listeners = new Set<() => void>();
let state = initialLockState(isFaceIdRequired(), activityOf(AppState.currentState));

function dispatch(event: LockEvent) {
  state = lockReducer(state, event);
  for (const listener of listeners) listener();
  if (shouldAutoPromptForUnlock(state)) void promptForUnlock();
}

async function promptForUnlock() {
  dispatch({ type: 'authenticationStarted' });
  let confirmation: DeviceOwnerConfirmation = 'denied';
  try {
    confirmation = await confirmDeviceOwner('Unlock Spentry');
  } finally {
    dispatch({ type: 'authenticationFinished', didUnlock: confirmation !== 'denied' });
  }
}

function reportActivity(status: typeof AppState.currentState) {
  dispatch({ type: 'activityChanged', activity: activityOf(status) });
}

function subscribe(listener: () => void) {
  listeners.add(listener);
  return () => listeners.delete(listener);
}

function currentLockState() {
  return state;
}

export function watchAppActivity() {
  const subscription = AppState.addEventListener('change', reportActivity);
  reportActivity(AppState.currentState);
  return () => subscription.remove();
}

export function useLockState(): LockState {
  return useSyncExternalStore(subscribe, currentLockState);
}

export function isAppLocked(): boolean {
  return state.isLocked;
}

export function unlock() {
  if (canPromptForUnlock(state)) void promptForUnlock();
}

export async function startRequiringFaceId(): Promise<DeviceOwnerConfirmation> {
  const confirmation = await confirmDeviceOwner('Confirm to lock Spentry');
  if (confirmation === 'confirmed') {
    setFaceIdRequired(true);
    dispatch({ type: 'requirementChanged', isRequired: true });
  }
  return confirmation;
}

export function stopRequiringFaceId() {
  setFaceIdRequired(false);
  dispatch({ type: 'requirementChanged', isRequired: false });
}
