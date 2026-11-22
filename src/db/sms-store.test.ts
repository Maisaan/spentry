import { beforeEach, describe, expect, it, vi } from 'vitest';

import { migrateDatabase, onWriteCommitted, writeTransaction, type Database } from './database';
import { createInMemoryDatabase } from './in-memory-database';
import {
  deleteUnrecognizedSms,
  ingestSms,
  listTransactions,
  listUnrecognizedSms,
  loadTransactionsOverview,
  reparseUnrecognizedSms,
} from './sms-store';

const BML_SMS =
  'Transaction from 2207 on 21/11/26 at 19:00:21 for MVR300.00 at STOCKMAN was processed. Reference No:xxxx, Approval Code:xxx.';
const MIB_SMS =
  'Your POS PURCHASE from ***7959 for 245.00 MVR at EYDIA, MV on 17.08.26 11:57 was processed successfully. Approval Code: xxx';
const RECEIVED_AT = new Date('2026-11-21T14:00:30Z');
const recognizeNothing = () => null;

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

  it('orders same-minute transactions by arrival, newest first', async () => {
    await ingestSms(db, MIB_SMS, RECEIVED_AT);
    await ingestSms(db, MIB_SMS.replace('EYDIA', 'SECOND SHOP'), RECEIVED_AT);

    const merchants = (await listTransactions(db)).map((t) => t.merchant);
    expect(merchants).toEqual(['SECOND SHOP', 'EYDIA']);
  });

  it('ignores the same SMS delivered twice', async () => {
    await ingestSms(db, BML_SMS, RECEIVED_AT);
    await ingestSms(db, `  ${BML_SMS}\n`, RECEIVED_AT);

    expect(await listTransactions(db)).toHaveLength(1);
  });

  it('rolls back the raw SMS when storing its transaction fails', async () => {
    const failingParse = () => {
      throw new Error('parser crashed');
    };
    await expect(ingestSms(db, BML_SMS, RECEIVED_AT, failingParse)).rejects.toThrow('parser crashed');

    expect(await loadTransactionsOverview(db)).toEqual({ transactions: [], unrecognizedCount: 0 });
  });

  it('keeps unrecognized SMS and parses them once a parser supports them', async () => {
    await ingestSms(db, BML_SMS, RECEIVED_AT, recognizeNothing);
    expect(await loadTransactionsOverview(db)).toMatchObject({ unrecognizedCount: 1 });

    await reparseUnrecognizedSms(db);

    expect(await loadTransactionsOverview(db)).toMatchObject({ unrecognizedCount: 0 });
    expect(await listTransactions(db)).toHaveLength(1);
  });

  it('reparses idempotently', async () => {
    await ingestSms(db, BML_SMS, RECEIVED_AT, recognizeNothing);
    await reparseUnrecognizedSms(db);
    await reparseUnrecognizedSms(db);

    expect(await listTransactions(db)).toHaveLength(1);
  });

  it('lists and deletes unrecognized SMS but never recognized ones', async () => {
    await ingestSms(db, 'Your OTP is 123456', RECEIVED_AT);
    await ingestSms(db, BML_SMS, RECEIVED_AT);

    const [otp] = await listUnrecognizedSms(db);
    expect(otp.body).toBe('Your OTP is 123456');

    await deleteUnrecognizedSms(db, otp.id);
    const recognizedSmsId = (await db.getFirstAsync<{ id: number }>('SELECT sms_id AS id FROM transactions'))!.id;
    await deleteUnrecognizedSms(db, recognizedSmsId);

    expect(await listUnrecognizedSms(db)).toEqual([]);
    expect(await listTransactions(db)).toHaveLength(1);
  });

  it('notifies once per committed write, after the commit', async () => {
    const seenDuringNotify: number[] = [];
    const listener = vi.fn(async () => {
      seenDuringNotify.push((await listTransactions(db)).length);
    });
    const unsubscribe = onWriteCommitted(listener);

    await ingestSms(db, BML_SMS, RECEIVED_AT);
    await vi.waitFor(() => expect(seenDuringNotify).toEqual([1]));
    unsubscribe();

    expect(listener).toHaveBeenCalledTimes(1);
  });

  it('runs overlapping writes one after another', async () => {
    const order: string[] = [];
    const slowWrite = writeTransaction(db, async () => {
      order.push('slow:start');
      await new Promise((resolve) => setTimeout(resolve, 10));
      order.push('slow:end');
    });
    const fastWrite = writeTransaction(db, async () => {
      order.push('fast');
    });

    await Promise.all([slowWrite, fastWrite]);
    expect(order).toEqual(['slow:start', 'slow:end', 'fast']);
  });

  it('keeps writing after an earlier write fails', async () => {
    const failed = writeTransaction(db, async () => {
      throw new Error('boom');
    });
    await expect(failed).rejects.toThrow('boom');

    await ingestSms(db, BML_SMS, RECEIVED_AT);
    expect(await listTransactions(db)).toHaveLength(1);
  });

  it('migrates an already migrated database without changes', async () => {
    await ingestSms(db, BML_SMS, RECEIVED_AT);
    await migrateDatabase(db);
    expect(await listTransactions(db)).toHaveLength(1);
  });

  it('refuses to open a database from a newer build', async () => {
    await db.execAsync('PRAGMA user_version = 99');
    await expect(migrateDatabase(db)).rejects.toThrow('newer than this build supports');
  });
});
