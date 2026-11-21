import { beforeEach, describe, expect, it } from 'vitest';

import { migrateDatabase, type Database } from './database';
import { createInMemoryDatabase } from './in-memory-database';
import {
  countUnrecognizedSms,
  ingestSms,
  listTransactions,
  reparseUnrecognizedSms,
} from './sms-store';

const BML_SMS =
  'Transaction from 2207 on 21/11/26 at 19:00:21 for MVR300.00 at STOCKMAN was processed. Reference No:xxxx, Approval Code:xxx.';
const MIB_SMS =
  'Your POS PURCHASE from ***7959 for 245.00 MVR at EYDIA, MV on 17.08.26 11:57 was processed successfully. Approval Code: xxx';
const RECEIVED_AT = new Date('2026-11-21T14:00:30Z');

describe('sms store', () => {
  let db: Database;

  beforeEach(async () => {
    db = createInMemoryDatabase();
    await migrateDatabase(db);
  });

  it('stores parsed transactions newest first', async () => {
    await ingestSms(db, MIB_SMS, RECEIVED_AT);
    await ingestSms(db, BML_SMS, RECEIVED_AT);

    const transactions = await listTransactions(db);
    expect(transactions.map((t) => t.merchant)).toEqual(['STOCKMAN', 'EYDIA']);
    expect(transactions[1]).toMatchObject({ bank: 'MIB', amountMinor: 24500, merchantCountry: 'MV' });
    expect(transactions[0].merchantCountry).toBeUndefined();
  });

  it('ignores the same SMS delivered twice', async () => {
    await ingestSms(db, BML_SMS, RECEIVED_AT);
    await ingestSms(db, `  ${BML_SMS}\n`, RECEIVED_AT);

    expect(await listTransactions(db)).toHaveLength(1);
  });

  it('keeps unrecognized SMS and parses them once a parser supports them', async () => {
    const futureFormat = 'Your ATM WITHDRAWAL happened somewhere';
    await ingestSms(db, futureFormat, RECEIVED_AT);
    expect(await countUnrecognizedSms(db)).toBe(1);

    await db.runAsync('UPDATE sms_messages SET body = ? WHERE body = ?', BML_SMS, futureFormat);
    await reparseUnrecognizedSms(db);

    expect(await countUnrecognizedSms(db)).toBe(0);
    expect(await listTransactions(db)).toHaveLength(1);
  });

  it('migrates an already migrated database without changes', async () => {
    await ingestSms(db, BML_SMS, RECEIVED_AT);
    await migrateDatabase(db);
    expect(await listTransactions(db)).toHaveLength(1);
  });
});
