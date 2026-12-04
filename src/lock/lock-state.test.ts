import { describe, expect, it } from 'vitest';

import {
  canPromptForUnlock,
  initialLockState,
  lockReducer,
  lockScreenMode,
  shouldAutoPromptForUnlock,
  type AppActivity,
  type LockEvent,
  type LockState,
} from './lock-state';

function after(state: LockState, ...events: LockEvent[]) {
  return events.reduce(lockReducer, state);
}

function activity(next: AppActivity): LockEvent {
  return { type: 'activityChanged', activity: next };
}

const promptSucceeds: LockEvent[] = [
  { type: 'authenticationStarted' },
  activity('inactive'),
  { type: 'authenticationFinished', didUnlock: true },
  activity('active'),
];

const promptIsCancelled: LockEvent[] = [
  { type: 'authenticationStarted' },
  activity('inactive'),
  { type: 'authenticationFinished', didUnlock: false },
  activity('active'),
];

const unlocked = after(initialLockState(true, 'active'), ...promptSucceeds);

describe('cold start', () => {
  it('is locked and prompts once the app is active', () => {
    const state = initialLockState(true, 'active');
    expect(lockScreenMode(state)).toBe('locked');
    expect(shouldAutoPromptForUnlock(state)).toBe(true);
  });

  it('does not prompt while the app was started in the background', () => {
    const state = initialLockState(true, 'background');
    expect(shouldAutoPromptForUnlock(state)).toBe(false);
    expect(canPromptForUnlock(state)).toBe(false);
    expect(shouldAutoPromptForUnlock(after(state, activity('active')))).toBe(true);
  });

  it('stays open when Face ID is not required', () => {
    const state = initialLockState(false, 'active');
    expect(lockScreenMode(state)).toBe('hidden');
    expect(shouldAutoPromptForUnlock(state)).toBe(false);
  });
});

describe('unlock prompt', () => {
  it('unlocks on success', () => {
    expect(lockScreenMode(unlocked)).toBe('hidden');
    expect(shouldAutoPromptForUnlock(unlocked)).toBe(false);
  });

  it('shows the app as soon as the prompt succeeds, before iOS reports the app active again', () => {
    const state = after(
      initialLockState(true, 'active'),
      { type: 'authenticationStarted' },
      activity('inactive'),
      { type: 'authenticationFinished', didUnlock: true },
    );
    expect(lockScreenMode(state)).toBe('hidden');
    expect(lockScreenMode(after(state, activity('active'), activity('inactive')))).toBe('privacyCover');
  });

  it('does not prompt again while one is in flight', () => {
    const state = after(initialLockState(true, 'active'), { type: 'authenticationStarted' }, activity('active'));
    expect(shouldAutoPromptForUnlock(state)).toBe(false);
    expect(canPromptForUnlock(state)).toBe(false);
  });

  it('stays locked after a cancel without prompting again, but allows a manual retry', () => {
    const state = after(initialLockState(true, 'active'), ...promptIsCancelled);
    expect(lockScreenMode(state)).toBe('locked');
    expect(shouldAutoPromptForUnlock(state)).toBe(false);
    expect(canPromptForUnlock(state)).toBe(true);
  });

  it('prompts again when the app comes back after a cancel', () => {
    const state = after(initialLockState(true, 'active'), ...promptIsCancelled, activity('background'), activity('active'));
    expect(shouldAutoPromptForUnlock(state)).toBe(true);
  });

  it('stays locked when a success resolves after the app left', () => {
    const state = after(
      initialLockState(true, 'active'),
      { type: 'authenticationStarted' },
      activity('background'),
      { type: 'authenticationFinished', didUnlock: true },
    );
    expect(lockScreenMode(state)).toBe('locked');
    expect(shouldAutoPromptForUnlock(after(state, activity('active')))).toBe(true);
  });
});

describe('leaving the app', () => {
  it('covers the content while inactive without locking', () => {
    const state = after(unlocked, activity('inactive'));
    expect(lockScreenMode(state)).toBe('privacyCover');
    expect(lockScreenMode(after(state, activity('active')))).toBe('hidden');
  });

  it('locks as soon as the app goes to the background', () => {
    const state = after(unlocked, activity('inactive'), activity('background'));
    expect(lockScreenMode(state)).toBe('locked');
    expect(shouldAutoPromptForUnlock(state)).toBe(false);
  });

  it('prompts when the app comes back', () => {
    const state = after(unlocked, activity('background'), activity('active'));
    expect(lockScreenMode(state)).toBe('locked');
    expect(shouldAutoPromptForUnlock(state)).toBe(true);
  });
});

describe('requirement', () => {
  it('never locks or covers when off', () => {
    const state = after(initialLockState(false, 'active'), activity('background'), activity('active'));
    expect(lockScreenMode(state)).toBe('hidden');
    expect(lockScreenMode(after(state, activity('inactive')))).toBe('hidden');
  });

  it('unlocks when turned off', () => {
    const state = after(initialLockState(true, 'active'), { type: 'requirementChanged', isRequired: false });
    expect(lockScreenMode(state)).toBe('hidden');
    expect(shouldAutoPromptForUnlock(state)).toBe(false);
  });

  it('stays unlocked when turned on from inside the app', () => {
    const state = after(initialLockState(false, 'active'), { type: 'requirementChanged', isRequired: true });
    expect(lockScreenMode(state)).toBe('hidden');
    expect(lockScreenMode(after(state, activity('inactive')))).toBe('privacyCover');
  });

  it('does not cover the app while the prompt that turned it on is still closing', () => {
    const state = after(initialLockState(false, 'active'), activity('inactive'), {
      type: 'requirementChanged',
      isRequired: true,
    });
    expect(lockScreenMode(state)).toBe('hidden');
    expect(lockScreenMode(after(state, activity('active'), activity('inactive')))).toBe('privacyCover');
  });
});
