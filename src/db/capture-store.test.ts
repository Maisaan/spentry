import { beforeEach, describe, expect, it } from 'vitest';

import { listSmsPurchasesSince } from './capture-store';
import { migrateDatabase, type Database } from './database';
import { createInMemoryDatabase } from './in-memory-database';
import { ingestSms, listUnrecognizedSms, logMissedPurchase, logPastedSms } from './sms-store';

const purchaseSms = (merchant: string, time: string) =>
  `Transaction from 2207 on 03/12/26 at ${time} for MVR300.00 at ${merchant} was processed. Reference No:x, Approval Code:y.`;
const RECEIVED_AT = new Date('2026-12-03T05:00:30Z');
const LOG_START = new Date('2026-12-03T00:00:00Z');

describe('capture store', () => {
  let db: Database;

  beforeEach(async () => {
    db = createInMemoryDatabase();
    await migrateDatabase(db);
  });

  it('tells how each purchase since the log began was logged, newest first', async () => {
    await ingestSms(db, purchaseSms('STOCKMAN', '10:00:21'), RECEIVED_AT);
    await logPastedSms(db, purchaseSms('FOODCO', '11:15:00'), new Date('2026-12-03T09:00:00Z'));
    await ingestSms(
      db,
      purchaseSms('TOO EARLY', '10:00:00').replace('03/12/26', '02/12/26'),
      new Date('2026-12-02T05:00:10Z'),
    );

    expect(await listSmsPurchasesSince(db, LOG_START)).toEqual([
      {
        merchant: 'FOODCO',
        occurredAt: '2026-12-03T11:15:00+05:00',
        receivedAt: '2026-12-03T09:00:00.000Z',
        loggedBy: 'pasted',
      },
      {
        merchant: 'STOCKMAN',
        occurredAt: '2026-12-03T10:00:21+05:00',
        receivedAt: '2026-12-03T05:00:30.000Z',
        loggedBy: 'automation',
      },
    ]);
  });

  it('marks a purchase logged from its payment password', async () => {
    await ingestSms(
      db,
      'Your One Time Password is 340421 for transaction MVR 1312.46 at STELCO. It will expire after 03/12/2026 10:35:25 MVT. Do not share your OTP',
      RECEIVED_AT,
    );
    const [password] = await listUnrecognizedSms(db);
    expect(password?.cardPassword).not.toBeNull();
    await logMissedPurchase(db, password.id);

    expect(await listSmsPurchasesSince(db, LOG_START)).toMatchObject([{ merchant: 'STELCO', loggedBy: 'password' }]);
  });
});
