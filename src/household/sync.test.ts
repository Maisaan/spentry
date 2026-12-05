import { beforeEach, describe, expect, it } from 'vitest';

import { migrateDatabase, type Database } from '@/db/database';
import { getHousehold, listHouseholdEntries, startHousehold, type OutgoingRecord } from '@/db/household-store';
import { createInMemoryDatabase } from '@/db/in-memory-database';
import { addCashTransaction } from '@/db/sms-store';
import type { CloudInboxEntry } from '@/native/household-cloud';

import { alignWithCloud, drainHouseholdInbox, pushHousehold } from './sync';

function fakeCloud(state: { role: 'owner' | 'participant'; myMemberId: string } | null = null) {
  const cloud = {
    outbox: [] as OutgoingRecord[],
    entries: [] as CloudInboxEntry[],
    failNextEnqueue: false,
    async state() {
      return state;
    },
    async enqueue(records: OutgoingRecord[]) {
      if (cloud.failNextEnqueue) {
        cloud.failNextEnqueue = false;
        throw new Error('disk full');
      }
      cloud.outbox.push(...records);
    },
    async inbox() {
      return [...cloud.entries];
    },
    async removeInboxEntries(ids: string[]) {
      cloud.entries = cloud.entries.filter((entry) => !ids.includes(entry.id));
    },
  };
  return cloud;
}

const BOTH_JOINED: CloudInboxEntry = {
  id: '1',
  kind: 'roster',
  members: [
    { memberId: 'a', isHead: true, isActive: true },
    { memberId: 'b', isHead: false, isActive: true },
  ],
};

let db: Database;

beforeEach(async () => {
  db = createInMemoryDatabase();
  await migrateDatabase(db);
  await startHousehold(db, { name: 'Home', myMemberId: 'a', isHead: true, myDisplayName: 'Aisha' });
});

describe('household sync', () => {
  it('hands new entries to the cloud once, and again if handing them over failed', async () => {
    const cloud = fakeCloud();
    cloud.entries = [BOTH_JOINED];
    await drainHouseholdInbox(db, cloud);
    await addCashTransaction(db, { merchant: 'Groceries', currency: 'MVR', amountMinor: 60000, category: 'groceries', occurredAt: new Date() });

    cloud.failNextEnqueue = true;
    await expect(pushHousehold(db, cloud)).rejects.toThrow('disk full');
    await pushHousehold(db, cloud);
    await pushHousehold(db, cloud);

    expect(cloud.outbox.map((r) => r.recordType)).toEqual(['Entry', 'Member', 'Settings']);
    expect(cloud.entries).toEqual([]);
  });

  it('ends the household when the cloud says so, and keeps what came after for the next one', async () => {
    const cloud = fakeCloud();
    cloud.entries = [
      BOTH_JOINED,
      { id: '2', kind: 'ended' },
      { id: '3', kind: 'record', recordType: 'Entry', recordName: 'Entry-x' },
    ];
    await drainHouseholdInbox(db, cloud);

    expect(await getHousehold(db)).toBeNull();
    expect(await listHouseholdEntries(db)).toEqual([]);
    expect(cloud.entries.map((e) => e.id)).toEqual(['3']);

    await startHousehold(db, { name: 'Next', myMemberId: 'a', isHead: false, myDisplayName: 'Aisha' });
    await drainHouseholdInbox(db, cloud);
    expect(cloud.entries).toEqual([]);
  });

  it('follows the cloud when the two disagree', async () => {
    await alignWithCloud(db, fakeCloud(null));
    expect(await getHousehold(db)).toBeNull();

    await alignWithCloud(db, fakeCloud({ role: 'participant', myMemberId: 'b' }));
    expect(await getHousehold(db)).toMatchObject({ myMemberId: 'b', isHead: false });
  });
});
