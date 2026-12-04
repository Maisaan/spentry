import { describe, expect, it } from 'vitest';

import {
  BACKGROUND_GRACE_MS,
  canPromptForUnlock,
  initialLockState,
  lockReducer,
  lockScreenMode,
  shouldAutoPromptForUnlock,
  type AppActivity,
  type LockEvent,
  type LockState,
} from './lock-state';

const START = 1_000_000;

function after(state: LockState, ...events: LockEvent[]) {
  return events.reduce(lockReducer, state);
}

function activity(next: AppActivity, at = START): LockEvent {
  return { type: 'activityChanged', activity: next, at };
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
    const state = after(
      initialLockState(true, 'active'),
      ...promptIsCancelled,
      activity('background'),
      activity('active', START + 1_000),
    );
    expect(shouldAutoPromptForUnlock(state)).toBe(true);
  });
});

describe('leaving the app', () => {
  it('covers the content while inactive or in the background', () => {
    expect(lockScreenMode(after(unlocked, activity('inactive')))).toBe('privacyCover');
    expect(lockScreenMode(after(unlocked, activity('inactive'), activity('background')))).toBe('privacyCover');
  });

  it('stays unlocked when back within the grace period', () => {
    const state = after(unlocked, activity('background'), activity('active', START + BACKGROUND_GRACE_MS - 1));
    expect(lockScreenMode(state)).toBe('hidden');
    expect(shouldAutoPromptForUnlock(state)).toBe(false);
  });

  it('locks and prompts once the grace period has passed', () => {
    const state = after(unlocked, activity('background'), activity('active', START + BACKGROUND_GRACE_MS));
    expect(lockScreenMode(state)).toBe('locked');
    expect(shouldAutoPromptForUnlock(state)).toBe(true);
  });

  it('measures each time away on its own', () => {
    const state = after(
      unlocked,
      activity('background'),
      activity('active', START + 40_000),
      activity('background', START + 50_000),
      activity('active', START + 90_000),
    );
    expect(lockScreenMode(state)).toBe('hidden');
  });

  it('does not lock for time spent inactive without leaving', () => {
    const state = after(unlocked, activity('inactive'), activity('active', START + 10 * BACKGROUND_GRACE_MS));
    expect(lockScreenMode(state)).toBe('hidden');
  });

  it('locks when the clock moved backwards while away', () => {
    const state = after(unlocked, activity('background'), activity('active', START - 1));
    expect(lockScreenMode(state)).toBe('locked');
  });
});

describe('requirement', () => {
  it('never locks or covers when off', () => {
    const state = after(
      initialLockState(false, 'active'),
      activity('background'),
      activity('active', START + 10 * BACKGROUND_GRACE_MS),
    );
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
});
