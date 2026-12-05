import { useSQLiteContext } from 'expo-sqlite';
import { createContext, use, useCallback, useEffect, useMemo, useRef, useState, type ReactNode } from 'react';
import { AppState } from 'react-native';

import { onWriteFinished } from '@/db/database';
import { endHousehold, startHousehold } from '@/db/household-store';
import { describeError } from '@/describe-error';
import { getHouseholdCloud, type HouseholdInvite } from '@/native/household-cloud';

import { alignWithCloud, drainHouseholdInbox, pushHousehold } from './sync';

type HouseholdActions = {
  isAvailable: boolean;
  /** The last sync problem, cleared by the next sync that works. */
  problem: string | null;
  invite: HouseholdInvite | null;
  create(name: string, myDisplayName: string): Promise<void>;
  manageMembers(): Promise<void>;
  join(myDisplayName: string): Promise<void>;
  declineInvite(): Promise<void>;
  leave(): Promise<void>;
};

const HouseholdContext = createContext<HouseholdActions | null>(null);

export function useHouseholdActions(): HouseholdActions {
  const actions = use(HouseholdContext);
  if (!actions) throw new Error('useHouseholdActions needs a HouseholdProvider.');
  return actions;
}

const PUSH_DELAY_MS = 500;
const cloud = getHouseholdCloud();

export function HouseholdProvider({ children }: { children: ReactNode }) {
  const db = useSQLiteContext();
  const [problem, setProblem] = useState<string | null>(null);
  const [invite, setInvite] = useState<HouseholdInvite | null>(null);
  const queue = useRef(Promise.resolve());

  // One sync step at a time, so a drain and a push never interleave their writes.
  const run = useCallback((step: () => Promise<void>) => {
    queue.current = queue.current.then(async () => {
      try {
        await step();
        setProblem(null);
      } catch (error) {
        setProblem(describeError(error));
      }
    });
    return queue.current;
  }, []);

  const syncNow = useCallback(() => {
    if (!cloud) return Promise.resolve();
    return run(async () => {
      await drainHouseholdInbox(db, cloud);
      await pushHousehold(db, cloud);
      await cloud.syncNow();
    });
  }, [db, run]);

  useEffect(() => {
    if (!cloud) return;
    const refreshInvite = () => cloud.pendingInvite().then((pending) => setInvite(pending));
    run(() => alignWithCloud(db, cloud)).then(syncNow);
    refreshInvite();

    let pushTimer: ReturnType<typeof setTimeout> | undefined;
    const unsubscribeWrites = onWriteFinished(() => {
      clearTimeout(pushTimer);
      pushTimer = setTimeout(() => run(() => pushHousehold(db, cloud)), PUSH_DELAY_MS);
    });
    const inboxSubscription = cloud.addListener('onInboxChange', () => run(() => drainHouseholdInbox(db, cloud)));
    const inviteSubscription = cloud.addListener('onInvite', refreshInvite);
    const appStateSubscription = AppState.addEventListener('change', (state) => {
      if (state === 'active') syncNow();
    });
    return () => {
      clearTimeout(pushTimer);
      unsubscribeWrites();
      inboxSubscription.remove();
      inviteSubscription.remove();
      appStateSubscription.remove();
    };
  }, [db, run, syncNow]);

  const actions = useMemo<HouseholdActions>(() => {
    const requireCloud = () => {
      if (!cloud) throw new Error('Households need the iPhone app.');
      return cloud;
    };
    return {
      isAvailable: cloud !== null,
      problem,
      invite,
      async create(name, myDisplayName) {
        const native = requireCloud();
        await ensureICloud(native);
        const { myMemberId } = await native.createHousehold(name.trim());
        await startHousehold(db, { name: name.trim(), myMemberId, isHead: true, myDisplayName });
        await syncNow();
      },
      async manageMembers() {
        await requireCloud().presentSharing();
      },
      async join(myDisplayName) {
        const native = requireCloud();
        await ensureICloud(native);
        const { myMemberId, householdName } = await native.acceptPendingInvite();
        setInvite(null);
        await startHousehold(db, { name: householdName, myMemberId, isHead: false, myDisplayName });
        await syncNow();
      },
      async declineInvite() {
        await requireCloud().discardPendingInvite();
        setInvite(null);
      },
      async leave() {
        await requireCloud().leaveHousehold();
        await endHousehold(db);
      },
    };
  }, [db, invite, problem, syncNow]);

  return <HouseholdContext value={actions}>{children}</HouseholdContext>;
}

async function ensureICloud(cloud: NonNullable<ReturnType<typeof getHouseholdCloud>>) {
  const status = await cloud.accountStatus();
  if (status !== 'available') throw new Error('Sign in to iCloud in Settings to use a household.');
}
