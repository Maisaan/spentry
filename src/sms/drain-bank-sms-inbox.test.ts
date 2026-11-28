import { beforeEach, describe, expect, it } from 'vitest';

import { migrateDatabase, type Database } from '@/db/database';
import { createInMemoryDatabase } from '@/db/in-memory-database';
import { ingestSms, listTransactions , sourceOf } from '@/db/sms-store';

import type { BankSmsInbox, BankSmsInboxEntry } from './bank-sms-inbox';
import { drainBankSmsInbox } from './drain-bank-sms-inbox';

const BML_SMS =
  'Transaction from 2207 on 21/11/26 at 19:00:21 for MVR300.00 at STOCKMAN was processed. Reference No:xxxx, Approval Code:xxx.';
const MIB_SMS =
  'Your POS PURCHASE from ***7959 for 245.00 MVR at EYDIA, MV on 17.08.26 11:57 was processed successfully. Approval Code: xxx';

function createFakeInbox(messages: string[]) {
  const entries = new Map<string, BankSmsInboxEntry>(
    messages.map((message, index) => [
      `entry-${index}`,
      { id: `entry-${index}`, message, receivedAt: Date.UTC(2026, 10, 21, 14, index) },
    ]),
  );
  let failRemovalOnce = false;
  const inbox: BankSmsInbox = {
    entries: async () => [...entries.values()],
    removeEntry: async (id) => {
      if (failRemovalOnce) {
        failRemovalOnce = false;
        throw new Error('removal failed');
      }
      entries.delete(id);
    },
  };
  return {
    inbox,
    remainingIds: () => [...entries.keys()],
    failNextRemoval: () => {
      failRemovalOnce = true;
    },
  };
}

describe('drainBankSmsInbox', () => {
  let db: Database;
  const ingest = (message: string, receivedAt: Date) => ingestSms(db, message, receivedAt);

  beforeEach(async () => {
    db = createInMemoryDatabase();
    await migrateDatabase(db);
  });

  it('stores every entry and empties the inbox', async () => {
    const fake = createFakeInbox([BML_SMS, MIB_SMS]);

    expect(await drainBankSmsInbox(fake.inbox, ingest)).toEqual({ failedCount: 0, firstError: undefined });
    expect(await listTransactions(db)).toHaveLength(2);
    expect(fake.remainingIds()).toEqual([]);
  });

  it('removes blank entries without storing them', async () => {
    const fake = createFakeInbox(['   ']);

    await drainBankSmsInbox(fake.inbox, ingest);

    expect(fake.remainingIds()).toEqual([]);
    expect(await db.getFirstAsync('SELECT * FROM sms_messages')).toBeNull();
  });

  it('keeps an entry whose ingest failed, reports it, and carries on with the rest', async () => {
    const fake = createFakeInbox([BML_SMS, MIB_SMS]);
    const failOnBml = async (message: string, receivedAt: Date) => {
      if (message === BML_SMS) throw new Error('disk full');
      await ingest(message, receivedAt);
    };

    const result = await drainBankSmsInbox(fake.inbox, failOnBml);

    expect(result.failedCount).toBe(1);
    expect(result.firstError).toEqual(new Error('disk full'));
    expect(fake.remainingIds()).toEqual(['entry-0']);
    expect((await listTransactions(db)).map(sourceOf)).toEqual(['MIB']);
  });

  it('does not duplicate a transaction when removal failed after it was stored', async () => {
    const fake = createFakeInbox([BML_SMS]);
    fake.failNextRemoval();

    expect((await drainBankSmsInbox(fake.inbox, ingest)).failedCount).toBe(1);
    expect((await drainBankSmsInbox(fake.inbox, ingest)).failedCount).toBe(0);

    expect(await listTransactions(db)).toHaveLength(1);
    expect(fake.remainingIds()).toEqual([]);
  });
});
