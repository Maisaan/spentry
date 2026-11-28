import { beforeEach, describe, expect, it, vi } from 'vitest';

import { migrateDatabase, onWriteCommitted, writeTransaction, type Database } from './database';
import { createInMemoryDatabase } from './in-memory-database';
import {
  deleteTransaction,
  deleteUnrecognizedSms,
  editTransaction,
  getTransactionDetail,
  ingestSms,
  listTransactions,
  listUnrecognizedSms,
  loadTransactionsOverview,
  logTransfer,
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
    expect(transactions[0]).toMatchObject({ kind: 'card', merchantCountry: undefined });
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

    expect(await loadTransactionsOverview(db)).toMatchObject({ transactions: [], unreadableSmsCount: 0 });
  });

  it('keeps unrecognized SMS and parses them once a parser supports them', async () => {
    await ingestSms(db, BML_SMS, RECEIVED_AT, recognizeNothing);
    expect(await loadTransactionsOverview(db)).toMatchObject({ unreadableSmsCount: 1 });

    await reparseUnrecognizedSms(db);

    expect(await loadTransactionsOverview(db)).toMatchObject({ unreadableSmsCount: 0 });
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

  describe('filters', () => {
    const OCTOBER_BML = BML_SMS.replace('21/11/26', '30/10/26').replace('STOCKMAN', 'CAFE');
    const NOVEMBER_MIB = MIB_SMS.replace('17.08.26', '17.11.26');

    beforeEach(async () => {
      await ingestSms(db, OCTOBER_BML, RECEIVED_AT);
      await ingestSms(db, BML_SMS, RECEIVED_AT);
      await ingestSms(db, NOVEMBER_MIB, RECEIVED_AT);
    });

    it('lists one month, including its first and last day', async () => {
      await ingestSms(db, BML_SMS.replace('21/11/26 at 19:00:21', '01/11/26 at 00:00:00').replace('STOCKMAN', 'FIRST'), RECEIVED_AT);
      await ingestSms(db, BML_SMS.replace('21/11/26 at 19:00:21', '30/11/26 at 23:59:59').replace('STOCKMAN', 'LAST'), RECEIVED_AT);

      const november = await listTransactions(db, { month: '2026-11' });
      expect(november.map((t) => t.merchant)).toEqual(['LAST', 'STOCKMAN', 'EYDIA', 'FIRST']);
    });

    it('lists one bank', async () => {
      const mib = await listTransactions(db, { bank: 'MIB' });
      expect(mib.map((t) => t.merchant)).toEqual(['EYDIA']);
    });

    it('searches merchants case-insensitively across months', async () => {
      expect((await listTransactions(db, { search: ' caf ' })).map((t) => t.merchant)).toEqual(['CAFE']);
    });

    it('treats LIKE wildcards in a search as literal text', async () => {
      expect(await listTransactions(db, { search: '%' })).toEqual([]);
      expect(await listTransactions(db, { search: '_' })).toEqual([]);
    });

    it('reports banks and whether earlier months have transactions', async () => {
      const november = await loadTransactionsOverview(db, { month: '2026-11' });
      expect(november).toMatchObject({
        banks: ['BML', 'MIB'],
        hasAnyTransactions: true,
        hasEarlierTransactions: true,
      });
      expect(await loadTransactionsOverview(db, { month: '2026-10' })).toMatchObject({ hasEarlierTransactions: false });
    });
  });

  it('loads a transaction with its original SMS', async () => {
    await ingestSms(db, BML_SMS, RECEIVED_AT);
    const [stored] = await listTransactions(db);

    expect(await getTransactionDetail(db, stored.id)).toEqual({ ...stored, smsBody: BML_SMS });
    expect(await getTransactionDetail(db, stored.id + 1)).toBeNull();
  });

  it('edits a transaction but keeps its original SMS', async () => {
    await ingestSms(db, BML_SMS, RECEIVED_AT);
    const [stored] = await listTransactions(db);

    await editTransaction(db, stored.id, { merchant: 'Stockman', currency: 'MVR', amountMinor: 32000 });

    expect(await getTransactionDetail(db, stored.id)).toMatchObject({
      merchant: 'Stockman',
      amountMinor: 32000,
      cardLast4: '2207',
      smsBody: BML_SMS,
    });
  });

  describe('merchant names', () => {
    const SECOND_STOCKMAN = BML_SMS.replace('19:00:21', '20:00:00').replace('MVR300.00', 'MVR50.00');

    it('renames a merchant on past and future purchases, and finds it by either name', async () => {
      await ingestSms(db, BML_SMS, RECEIVED_AT);
      const [first] = await listTransactions(db);

      await editTransaction(db, first.id, { merchant: 'Stockman', currency: 'MVR', amountMinor: 30000 });
      await ingestSms(db, SECOND_STOCKMAN, RECEIVED_AT);

      const purchases = await listTransactions(db);
      expect(purchases.map((t) => [t.merchant, t.amountMinor])).toEqual([
        ['Stockman', 5000],
        ['Stockman', 30000],
      ]);
      expect(purchases[0]).toMatchObject({ merchantInSms: 'STOCKMAN' });
      expect(await listTransactions(db, { search: 'stockm' })).toHaveLength(2);
      expect(await listTransactions(db, { search: 'Stockman' })).toHaveLength(2);
    });

    it('changes an amount on one purchase only', async () => {
      await ingestSms(db, BML_SMS, RECEIVED_AT);
      await ingestSms(db, SECOND_STOCKMAN, RECEIVED_AT);
      const [latest] = await listTransactions(db);

      await editTransaction(db, latest.id, { merchant: 'STOCKMAN', currency: 'MVR', amountMinor: 6000 });

      expect((await listTransactions(db)).map((t) => t.amountMinor)).toEqual([6000, 30000]);
    });

    it('goes back to the bank’s name when renamed to it', async () => {
      await ingestSms(db, BML_SMS, RECEIVED_AT);
      const [purchase] = await listTransactions(db);

      await editTransaction(db, purchase.id, { merchant: 'Stockman', currency: 'MVR', amountMinor: 30000 });
      await editTransaction(db, purchase.id, { merchant: 'STOCKMAN', currency: 'MVR', amountMinor: 30000 });

      expect(await db.getAllAsync('SELECT * FROM merchant_names')).toEqual([]);
    });

    it('renames a transfer on its own', async () => {
      await ingestSms(db, 'BML Internet Banking: Your One Time Password is 566302. Do not share your OTP.', RECEIVED_AT);
      await ingestSms(db, 'BML Internet Banking: Your One Time Password is 777777. Do not share your OTP.', RECEIVED_AT);
      const otps = await listUnrecognizedSms(db);
      for (const otp of otps) await logTransfer(db, otp.id, { recipient: 'Ali', currency: 'MVR', amountMinor: 100 });
      const [transfer] = await listTransactions(db);

      await editTransaction(db, transfer.id, { merchant: 'Ali Mohamed', currency: 'MVR', amountMinor: 100 });

      expect((await listTransactions(db)).map((t) => t.merchant).sort()).toEqual(['Ali', 'Ali Mohamed']);
    });
  });

  it('deletes a transaction for good, so reparsing does not bring it back', async () => {
    await ingestSms(db, BML_SMS, RECEIVED_AT);
    const [stored] = await listTransactions(db);

    await deleteTransaction(db, stored.id);
    await reparseUnrecognizedSms(db);

    expect(await loadTransactionsOverview(db)).toMatchObject({ transactions: [], unreadableSmsCount: 0 });
  });

  it('counts possible transfers apart from unreadable SMS', async () => {
    await ingestSms(db, 'BML Internet Banking: Your One Time Password is 566302. Do not share your OTP.', RECEIVED_AT);
    await ingestSms(db, 'Your OTP is 123456', RECEIVED_AT);

    expect(await loadTransactionsOverview(db)).toMatchObject({ possibleTransferCount: 1, unreadableSmsCount: 1 });
  });

  it('refuses to log a transfer against an SMS that is not a one-time password', async () => {
    await ingestSms(db, 'Your OTP is 123456', RECEIVED_AT);
    const [sms] = await listUnrecognizedSms(db);

    await expect(logTransfer(db, sms.id, { recipient: 'Ali', currency: 'MVR', amountMinor: 100 })).rejects.toThrow(
      'no longer waiting',
    );
  });

  it('keeps card transactions when upgrading from the first schema', async () => {
    const legacy = createInMemoryDatabase();
    await legacy.execAsync(`
      CREATE TABLE sms_messages (id INTEGER PRIMARY KEY, body TEXT NOT NULL UNIQUE, received_at TEXT NOT NULL);
      CREATE TABLE transactions (
        id INTEGER PRIMARY KEY,
        sms_id INTEGER NOT NULL UNIQUE REFERENCES sms_messages (id) ON DELETE CASCADE,
        bank TEXT NOT NULL, card_last4 TEXT NOT NULL, occurred_at TEXT NOT NULL, currency TEXT NOT NULL,
        amount_minor INTEGER NOT NULL, merchant TEXT NOT NULL, merchant_country TEXT, reference_no TEXT,
        approval_code TEXT NOT NULL
      );
      INSERT INTO sms_messages VALUES (1, 'sms', '2026-11-21T14:00:30.000Z');
      INSERT INTO transactions VALUES (7, 1, 'BML', '2207', '2026-11-21T19:00:21+05:00', 'MVR', 30000, 'STOCKMAN', NULL, 'x', 'y');
      PRAGMA user_version = 1;
    `);

    await migrateDatabase(legacy);

    expect(await listTransactions(legacy)).toEqual([
      {
        id: 7,
        kind: 'card',
        bank: 'BML',
        cardLast4: '2207',
        occurredAt: '2026-11-21T19:00:21+05:00',
        currency: 'MVR',
        amountMinor: 30000,
        merchant: 'STOCKMAN',
        merchantInSms: 'STOCKMAN',
        merchantCountry: undefined,
        referenceNo: 'x',
        approvalCode: 'y',
      },
    ]);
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
