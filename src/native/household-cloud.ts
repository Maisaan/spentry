import { requireOptionalNativeModule, type EventSubscription } from 'expo';

import type { HouseholdRecordType, OutgoingRecord, RosterMember } from '@/db/household-store';

export type CloudAccountStatus = 'available' | 'noAccount' | 'restricted' | 'temporarilyUnavailable' | 'couldNotDetermine';

/** A missing payload is a deletion. */
export type CloudInboxEntry =
  | { id: string; kind: 'record'; recordType: HouseholdRecordType; recordName: string; payload?: string }
  | { id: string; kind: 'roster'; members: RosterMember[] }
  | { id: string; kind: 'ended' };

export type HouseholdInvite = { householdName: string; ownerName?: string };

export type HouseholdCloud = {
  accountStatus(): Promise<CloudAccountStatus>;
  state(): Promise<{ role: 'owner' | 'participant'; myMemberId: string } | null>;
  createHousehold(name: string): Promise<{ myMemberId: string }>;
  presentSharing(): Promise<void>;
  pendingInvite(): Promise<HouseholdInvite | null>;
  acceptPendingInvite(): Promise<{ myMemberId: string; householdName: string }>;
  discardPendingInvite(): Promise<void>;
  leaveHousehold(): Promise<void>;
  enqueue(records: OutgoingRecord[]): Promise<void>;
  inbox(): Promise<CloudInboxEntry[]>;
  removeInboxEntries(ids: string[]): Promise<void>;
  syncNow(): Promise<void>;
  addListener(event: 'onInboxChange' | 'onInvite', listener: () => void): EventSubscription;
};

// Native side: native/HouseholdSync*.swift. Missing on web and in Expo Go.
export function getHouseholdCloud(): HouseholdCloud | null {
  return requireOptionalNativeModule<HouseholdCloud>('HouseholdSync');
}
