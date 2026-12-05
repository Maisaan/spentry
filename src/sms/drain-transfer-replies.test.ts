import { beforeEach, describe, expect, it } from 'vitest';

import type { TransferReplies, TransferReplyEntry } from '@/modules/transfer-notifications';
import { migrateDatabase, type Database } from '@/db/database';
import { createInMemoryDatabase } from '@/db/in-memory-database';
import { ingestSms, listTransactions, listUnrecognizedSms } from '@/db/sms-store';

import { drainTransferReplies } from './drain-transfer-replies';

const BML_OTP =
  'BML Internet Banking: Your One Time Password is 566302. It will expire after use or after 11/11/2026 10:11:08 MVT. Do not share your OTP.';
const OTP_RECEIVED_AT = new Date('2026-11-11T05:06:08Z');

function fakeReplies(entries: TransferReplyEntry[]): TransferReplies & { remaining: TransferReplyEntry[] } {
  const store = {
    remaining: [...entries],
    async entries() {
      return [...store.remaining];
    },
    async removeEntry(id: string) {
      store.remaining = store.remaining.filter((entry) => entry.id !== id);
    },
  };
  return store;
}

describe('drainTransferReplies', () => {
  let db: Database;

  beforeEach(async () => {
    db = createInMemoryDatabase();
    await migrateDatabase(db);
    await ingestSms(db, BML_OTP, OTP_RECEIVED_AT);
  });

  it('logs a transfer from a notification reply, timed when the OTP was issued', async () => {
    const replies = fakeReplies([{ id: '1', smsMessage: ` ${BML_OTP}`, action: 'log', text: 'Ali, 500' }]);

    expect(await drainTransferReplies(db, replies)).toEqual({ failedCount: 0, firstError: undefined });

    expect(await listTransactions(db)).toEqual([
      {
        id: expect.any(Number),
        kind: 'transfer',
        bank: 'BML',
        occurredAt: '2026-11-11T10:09:08+05:00',
        currency: 'MVR',
        amountMinor: 50000,
        merchant: 'Ali',
        isNamed: true,
        category: 'transfers',
        lending: null,
        isSelfTransfer: false,
        hasSms: true,
        householdVisibility: null,
        householdRecordName: null,
      },
    ]);
    expect(await listUnrecognizedSms(db)).toEqual([]);
    expect(replies.remaining).toEqual([]);
  });

  it('forgets the OTP when the reply says it was not a transfer', async () => {
    await drainTransferReplies(db, fakeReplies([{ id: '1', smsMessage: BML_OTP, action: 'dismiss' }]));

    expect(await listUnrecognizedSms(db)).toEqual([]);
    expect(await listTransactions(db)).toEqual([]);
  });

  it('leaves the OTP in review when the reply cannot be read', async () => {
    const replies = fakeReplies([{ id: '1', smsMessage: BML_OTP, action: 'log', text: 'Ali 500' }]);
    await drainTransferReplies(db, replies);

    expect(await listUnrecognizedSms(db)).toMatchObject([{ body: BML_OTP, possibleTransferBank: 'BML' }]);
    expect(replies.remaining).toEqual([]);
  });

  it('logs a transfer once even if the same reply is delivered twice', async () => {
    const reply: TransferReplyEntry = { id: '1', smsMessage: BML_OTP, action: 'log', text: 'Ali, 500' };
    await drainTransferReplies(db, fakeReplies([reply, { ...reply, id: '2' }]));

    expect(await listTransactions(db)).toHaveLength(1);
  });

  it('drops replies whose SMS is gone', async () => {
    const replies = fakeReplies([{ id: '1', smsMessage: 'unknown', action: 'log', text: 'Ali, 500' }]);
    await drainTransferReplies(db, replies);

    expect(replies.remaining).toEqual([]);
    expect(await listTransactions(db)).toEqual([]);
  });
});
