import { beforeEach, describe, expect, it } from 'vitest';

import { migrateDatabase, type Database } from './database';
import {
  applyInbound,
  collectOutgoing,
  endHousehold,
  getHousehold,
  listHouseholdEntries,
  markHandedOff,
  reconcileHousehold,
  saveRatio,
  setHouseholdVisibility,
  setMyDisplayName,
  setShared,
  setSharePaid,
  startHousehold,
  transactionHouseholdState,
  type InboundChange,
} from './household-store';
import { createInMemoryDatabase } from './in-memory-database';
import { addRepayment, markAsLent } from './lending-store';
import { addCashTransaction, deleteTransaction, editTransaction, ingestSms, setSelfTransfer } from './sms-store';

const BML_SMS =
  'Transaction from 2207 on 21/11/26 at 19:00:21 for MVR300.00 at STOCKMAN was processed. Reference No:xxxx, Approval Code:xxx.';
const MIB_TRANSFER_SMS =
  'Fund Transfer from your account 90103***91000 for MVR 1.00 was processed on 04/12/2026 18:08:29. Ref. no. 123-456';
const ACTIVATED_AT = new Date('2026-12-01T00:00:00Z');
const BOTH_JOINED: InboundChange = {
  type: 'roster',
  members: [
    { memberId: 'a', isHead: true, isActive: true },
    { memberId: 'b', isHead: false, isActive: true },
  ],
};

let db: Database;
let names: number;
const nextName = () => `Entry-${++names}`;

async function addCash(merchant: string, amountMinor: number) {
  await addCashTransaction(db, { merchant, currency: 'MVR', amountMinor, category: 'groceries', occurredAt: new Date('2026-12-02T10:00:00Z') });
  const row = await db.getFirstAsync<{ id: number }>('SELECT MAX(id) AS id FROM transactions');
  return row!.id;
}

async function startAsHead() {
  await startHousehold(db, { name: 'Home', myMemberId: 'a', isHead: true, myDisplayName: 'Aisha' });
}

beforeEach(async () => {
  db = createInMemoryDatabase();
  await migrateDatabase(db);
  names = 0;
});

describe('household store', () => {
  it('keeps everything private until a second person joins, and older history private after', async () => {
    const before = await addCash('Old rent', 500000);
    await startAsHead();
    expect(await reconcileHousehold(db, nextName)).toBe(false);

    await applyInbound(db, [BOTH_JOINED], ACTIVATED_AT);
    const after = await addCash('Groceries', 60000);
    await reconcileHousehold(db, nextName);

    expect((await getHousehold(db))?.activatedAt).toBe(ACTIVATED_AT.toISOString());
    expect(await transactionHouseholdState(db, before)).toEqual({ isVisible: false, entry: null });
    expect(await transactionHouseholdState(db, after)).toMatchObject({
      isVisible: true,
      entry: { recordName: 'Entry-1', title: 'Groceries', amountMinor: 60000, memberName: 'Aisha', isMine: true, split: null },
    });
    expect(await reconcileHousehold(db, nextName)).toBe(false);
  });

  it('keeps an SMS that arrived before the household private, even when it is read later', async () => {
    await startAsHead();
    await applyInbound(db, [BOTH_JOINED], ACTIVATED_AT);
    await ingestSms(db, BML_SMS, new Date('2026-11-21T14:00:30Z'));
    await ingestSms(db, BML_SMS.replace('19:00:21', '19:05:00'), new Date('2026-12-03T14:00:30Z'));
    await reconcileHousehold(db, nextName);

    expect((await listHouseholdEntries(db)).map((e) => e.occurredAt)).toEqual(['2026-11-21T19:05:00+05:00']);
  });

  it('never shows self transfers, and takes an entry back when it is hidden or deleted', async () => {
    await startAsHead();
    await applyInbound(db, [BOTH_JOINED], ACTIVATED_AT);
    const groceries = await addCash('Groceries', 60000);
    const dinner = await addCash('Dinner', 30000);
    await reconcileHousehold(db, nextName);
    await markHandedOff(db, await collectOutgoing(db));

    await setHouseholdVisibility(db, groceries, false);
    await deleteTransaction(db, dinner);
    await reconcileHousehold(db, nextName);
    const outgoing = await collectOutgoing(db);
    expect(outgoing.filter((r) => r.recordType === 'Entry')).toEqual([
      { recordType: 'Entry', recordName: 'Entry-1', revision: 2, payload: null },
      { recordType: 'Entry', recordName: 'Entry-2', revision: 2, payload: null },
    ]);
    await markHandedOff(db, outgoing);
    expect(await db.getAllAsync('SELECT record_name FROM household_entries')).toEqual([]);

    await setHouseholdVisibility(db, groceries, true);
    expect(await transactionHouseholdState(db, groceries)).toMatchObject({
      entry: { recordName: expect.stringMatching(/^Entry-[0-9a-f]{32}$/) },
    });
  });

  it('drops an entry that never left the phone without sending a deletion', async () => {
    await startAsHead();
    await applyInbound(db, [BOTH_JOINED], ACTIVATED_AT);
    const groceries = await addCash('Groceries', 60000);
    await reconcileHousehold(db, nextName);
    await setHouseholdVisibility(db, groceries, false);

    expect((await collectOutgoing(db)).filter((r) => r.recordType === 'Entry')).toEqual([]);
  });

  it('shows transfers by their bank name, but never self transfers', async () => {
    await startAsHead();
    await applyInbound(db, [BOTH_JOINED], ACTIVATED_AT);
    await ingestSms(db, MIB_TRANSFER_SMS, new Date('2026-12-04T13:08:35Z'));
    await reconcileHousehold(db, nextName);
    expect(await listHouseholdEntries(db)).toMatchObject([{ title: 'MIB transfer', kind: 'transfer' }]);

    await setSelfTransfer(db, 1, true);
    await reconcileHousehold(db, nextName);
    expect(await listHouseholdEntries(db)).toEqual([]);
  });

  it('splits a shared expense by the head’s ratio and keeps that split when the ratio changes', async () => {
    await startAsHead();
    await applyInbound(db, [BOTH_JOINED], ACTIVATED_AT);
    await saveRatio(db, { a: 6000, b: 4000 });
    const rent = await addCash('Rent', 400000);

    await setShared(db, rent, true);
    await saveRatio(db, { a: 5000, b: 5000 });
    expect((await transactionHouseholdState(db, rent))?.entry?.split).toEqual({
      ratio: { a: 6000, b: 4000 },
      shares: { a: 240000, b: 160000 },
      paid: [],
    });

    await editTransaction(db, rent, { merchant: 'Rent', currency: 'MVR', amountMinor: 400001 });
    await reconcileHousehold(db, nextName);
    expect((await transactionHouseholdState(db, rent))?.entry?.split?.shares).toEqual({ a: 240001, b: 160000 });

    const entry = (await transactionHouseholdState(db, rent))!.entry!;
    await setSharePaid(db, entry.recordName, 'b', true);
    expect((await transactionHouseholdState(db, rent))?.entry?.split?.paid).toEqual(['b']);
  });

  it('won’t share money you lent, and drops the split once it is marked lent', async () => {
    await startAsHead();
    await applyInbound(db, [BOTH_JOINED], ACTIVATED_AT);
    const loan = await addCash('Ali', 10000);
    await setShared(db, loan, true);

    await markAsLent(db, loan);
    await addRepayment(db, loan, { amountMinor: 4000, repaidAt: new Date('2026-12-03T10:00:00Z') });
    await reconcileHousehold(db, nextName);
    expect((await transactionHouseholdState(db, loan))?.entry).toMatchObject({ split: null, lentRepaidMinor: 4000 });
    await expect(setShared(db, loan, true)).rejects.toThrow('lent');
  });

  it('refuses to share before the household can see it', async () => {
    const coffee = await addCash('Coffee', 5000);
    await expect(setShared(db, coffee, true)).rejects.toThrow('visible');
  });

  it('only lets the head change the ratio, and only to one covering everyone', async () => {
    await startHousehold(db, { name: 'Home', myMemberId: 'b', isHead: false, myDisplayName: 'Bilal' });
    await applyInbound(db, [BOTH_JOINED], ACTIVATED_AT);
    await expect(saveRatio(db, { a: 5000, b: 5000 })).rejects.toThrow('head');

    await endHousehold(db);
    await startAsHead();
    await applyInbound(db, [BOTH_JOINED], ACTIVATED_AT);
    await expect(saveRatio(db, { a: 10000 })).rejects.toThrow('100%');
  });

  it('sends your member record, the head’s settings and entries once each revision', async () => {
    await startAsHead();
    await applyInbound(db, [BOTH_JOINED], ACTIVATED_AT);
    await addCash('Groceries', 60000);
    await reconcileHousehold(db, nextName);

    const outgoing = await collectOutgoing(db);
    expect(outgoing.map(({ recordType, recordName, revision }) => [recordType, recordName, revision])).toEqual([
      ['Entry', 'Entry-1', 1],
      ['Member', 'Member-a', 1],
      ['Settings', 'Settings', 1],
    ]);
    expect(JSON.parse(outgoing[0].payload!)).toEqual({
      v: 1,
      memberId: 'a',
      occurredAt: '2026-12-02T15:00:00+05:00',
      kind: 'cash',
      currency: 'MVR',
      amountMinor: 60000,
      title: 'Groceries',
      category: 'groceries',
      split: null,
      lentRepaidMinor: null,
    });
    await markHandedOff(db, outgoing);
    expect(await collectOutgoing(db)).toEqual([]);

    await setMyDisplayName(db, ' Aish ');
    expect(await collectOutgoing(db)).toEqual([
      { recordType: 'Member', recordName: 'Member-a', revision: 2, payload: '{"v":1,"memberId":"a","displayName":"Aish"}' },
    ]);
  });

  it('applies what others send, keeps its own copies, and follows the roster', async () => {
    await startHousehold(db, { name: 'Invite', myMemberId: 'b', isHead: false, myDisplayName: 'Bilal' });
    const remoteEntry = {
      v: 1,
      memberId: 'a',
      occurredAt: '2026-12-02T15:00:00+05:00',
      kind: 'card',
      currency: 'MVR',
      amountMinor: 60000,
      title: 'Groceries',
      category: 'groceries',
      split: { ratio: { a: 5000, b: 5000 }, shares: { a: 30000, b: 30000 }, paid: [] },
      lentRepaidMinor: null,
    };
    await applyInbound(
      db,
      [
        { type: 'record', recordType: 'Settings', recordName: 'Settings', payload: '{"v":1,"name":"Home","ratio":{"a":7000,"b":3000}}' },
        { type: 'record', recordType: 'Member', recordName: 'Member-a', payload: '{"v":1,"memberId":"a","displayName":"Aisha"}' },
        { type: 'record', recordType: 'Member', recordName: 'Member-b', payload: '{"v":1,"memberId":"b","displayName":"Old name"}' },
        { type: 'record', recordType: 'Entry', recordName: 'Entry-x', payload: JSON.stringify(remoteEntry) },
        BOTH_JOINED,
      ],
      ACTIVATED_AT,
    );

    expect(await getHousehold(db)).toEqual({
      name: 'Home',
      myMemberId: 'b',
      isHead: false,
      activatedAt: ACTIVATED_AT.toISOString(),
      members: [
        { memberId: 'a', displayName: 'Aisha', isHead: true, isActive: true },
        { memberId: 'b', displayName: 'Bilal', isHead: false, isActive: true },
      ],
      savedRatio: { a: 7000, b: 3000 },
      ratio: { a: 7000, b: 3000 },
    });
    expect(await listHouseholdEntries(db)).toMatchObject([
      { recordName: 'Entry-x', memberName: 'Aisha', isMine: false, split: { shares: { a: 30000, b: 30000 } } },
    ]);

    await applyInbound(db, [
      { type: 'record', recordType: 'Entry', recordName: 'Entry-x', payload: null },
      { type: 'roster', members: [{ memberId: 'a', isHead: true, isActive: true }] },
    ]);
    expect(await listHouseholdEntries(db)).toEqual([]);
    expect((await getHousehold(db))?.members.map((m) => [m.memberId, m.isActive])).toEqual([
      ['a', true],
      ['b', true],
    ]);
  });

  it('ignores a record of its own coming back', async () => {
    await startAsHead();
    await applyInbound(db, [BOTH_JOINED], ACTIVATED_AT);
    await addCash('Groceries', 60000);
    await reconcileHousehold(db, nextName);
    await applyInbound(db, [{ type: 'record', recordType: 'Entry', recordName: 'Entry-1', payload: null }]);
    expect(await listHouseholdEntries(db)).toHaveLength(1);
  });

  it('stops at a record from a newer version instead of skipping it', async () => {
    await startAsHead();
    await expect(
      applyInbound(db, [{ type: 'record', recordType: 'Member', recordName: 'Member-b', payload: '{"v":2}' }]),
    ).rejects.toThrow('newer version');
  });

  it('forgets the household and every visibility choice when it ends', async () => {
    await startAsHead();
    await applyInbound(db, [BOTH_JOINED], ACTIVATED_AT);
    const groceries = await addCash('Groceries', 60000);
    await reconcileHousehold(db, nextName);

    await endHousehold(db);
    expect(await getHousehold(db)).toBeNull();
    expect(await db.getAllAsync('SELECT household_visibility, household_record_name FROM transactions WHERE id = ?', groceries)).toEqual([
      { household_visibility: null, household_record_name: null },
    ]);
    expect(await db.getAllAsync('SELECT * FROM household_entries')).toEqual([]);
  });
});
