import { beforeEach, describe, expect, it, vi } from 'vitest';

import { MIGRATIONS, migrateDatabase, onWriteFinished, writeTransaction, type Database } from './database';
import { createInMemoryDatabase } from './in-memory-database';
import { listRepayments, markAsLent } from './lending-store';
import {
  addCashTransaction,
  deleteTransaction,
  deleteUnrecognizedSms,
  editTransaction,
  findTransferLikeSlip,
  getTransactionDetail,
  ingestSms,
  lastCashCategoryFor,
  listTransactions,
  listUsedCurrencies,
  listSmsToReview,
  listUnrecognizedSms,
  loadTransactionsOverview,
  logMissedPurchase,
  logPastedSms,
  logSlipTransfer,
  logTransfer,
  reparseUnrecognizedSms,
  setSelfTransfer,
  setTransactionCategory,
} from './sms-store';

const BML_SMS =
  'Transaction from 2207 on 21/11/26 at 19:00:21 for MVR300.00 at STOCKMAN was processed. Reference No:xxxx, Approval Code:xxx.';
const MIB_SMS =
  'Your POS PURCHASE from ***7959 for 245.00 MVR at EYDIA, MV on 17.08.26 11:57 was processed successfully. Approval Code: xxx';
const RECEIVED_AT = new Date('2026-11-21T14:00:30Z');
const recognizeNothing = () => null;

// Columns every schema since cash entries has, so migration tests can compare before and after.
function transactionRows(db: Database) {
  return db.getAllAsync(
    `SELECT id, sms_id, kind, bank, card_last4, occurred_at, currency, amount_minor, merchant,
            merchant_country, reference_no, approval_code, category
     FROM transactions ORDER BY id`,
  );
}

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

  it('notifies once per finished write, after the commit', async () => {
    const seenDuringNotify: number[] = [];
    const listener = vi.fn(async () => {
      seenDuringNotify.push((await listTransactions(db)).length);
    });
    const unsubscribe = onWriteFinished(listener);

    await ingestSms(db, BML_SMS, RECEIVED_AT);
    await vi.waitFor(() => expect(seenDuringNotify).toEqual([1]));
    unsubscribe();

    expect(listener).toHaveBeenCalledTimes(1);
  });

  it('notifies after a write rolls back, so reads that saw it load again', async () => {
    const listener = vi.fn();
    const unsubscribe = onWriteFinished(listener);

    const failed = writeTransaction(db, async () => {
      await db.runAsync("INSERT INTO sms_messages (body, received_at) VALUES ('x', '2026-01-01T00:00:00Z')");
      throw new Error('boom');
    });
    await expect(failed).rejects.toThrow('boom');
    unsubscribe();

    expect(listener).toHaveBeenCalledTimes(1);
    expect(await db.getAllAsync('SELECT id FROM sms_messages')).toEqual([]);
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
      const mib = await listTransactions(db, { source: 'MIB' });
      expect(mib.map((t) => t.merchant)).toEqual(['EYDIA']);
    });

    it('searches merchants case-insensitively across months', async () => {
      expect((await listTransactions(db, { search: ' caf ' })).map((t) => t.merchant)).toEqual(['CAFE']);
    });

    it('treats LIKE wildcards in a search as literal text', async () => {
      expect(await listTransactions(db, { search: '%' })).toEqual([]);
      expect(await listTransactions(db, { search: '_' })).toEqual([]);
    });

    it('reports sources and whether earlier months have transactions', async () => {
      const november = await loadTransactionsOverview(db, { month: '2026-11' });
      expect(november).toMatchObject({
        sources: ['BML', 'MIB'],
        hasAnyTransactions: true,
        hasEarlierTransactions: true,
      });
      expect(await loadTransactionsOverview(db, { month: '2026-10' })).toMatchObject({ hasEarlierTransactions: false });
    });
  });

  it('loads a transaction with its original SMS', async () => {
    await ingestSms(db, BML_SMS, RECEIVED_AT);
    const [stored] = await listTransactions(db);

    expect(await getTransactionDetail(db, stored.id)).toEqual({ ...stored, smsBody: BML_SMS, slipText: null });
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

      expect(await db.getAllAsync('SELECT * FROM merchant_profiles')).toEqual([]);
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

  describe('cash and categories', () => {
    it('remembers the category of earlier cash spending at the same place, ignoring case', async () => {
      const spend = { currency: 'MVR', amountMinor: 5000 };
      await addCashTransaction(db, { ...spend, merchant: 'Kafe Rasa', category: 'other', occurredAt: new Date('2026-11-01T03:00:00Z') });
      await addCashTransaction(db, { ...spend, merchant: 'Kafe Rasa', category: 'food', occurredAt: new Date('2026-11-02T03:00:00Z') });

      expect(await lastCashCategoryFor(db, ' kafe rasa ')).toBe('food');
      expect(await lastCashCategoryFor(db, 'Somewhere new')).toBeNull();
    });

    it('lists the currencies already used, most used first', async () => {
      const spend = { merchant: 'Shop', category: 'other' as const, occurredAt: new Date('2026-11-01T03:00:00Z') };
      await addCashTransaction(db, { ...spend, currency: 'USD', amountMinor: 100 });
      await addCashTransaction(db, { ...spend, currency: 'MVR', amountMinor: 100 });
      await addCashTransaction(db, { ...spend, currency: 'MVR', amountMinor: 200 });

      expect(await listUsedCurrencies(db)).toEqual(['MVR', 'USD']);
    });

    it('adds cash spending with no SMS, filed under Cash', async () => {
      await ingestSms(db, BML_SMS, RECEIVED_AT);
      await addCashTransaction(db, {
        merchant: 'Fish market',
        currency: 'MVR',
        amountMinor: 12000,
        category: 'groceries',
        occurredAt: new Date('2026-11-21T03:00:00Z'),
      });

      const cash = await listTransactions(db, { source: 'Cash' });
      expect(cash).toEqual([
        {
          id: expect.any(Number),
          kind: 'cash',
          occurredAt: '2026-11-21T08:00:00+05:00',
          currency: 'MVR',
          amountMinor: 12000,
          merchant: 'Fish market',
          category: 'groceries',
          lending: null,
          isSelfTransfer: false,
          hasSms: false,
          householdVisibility: null,
          householdRecordName: null,
        },
      ]);
      expect(await getTransactionDetail(db, cash[0].id)).toMatchObject({ smsBody: null });
      expect(await loadTransactionsOverview(db)).toMatchObject({ sources: ['BML', 'Cash'] });

      await deleteTransaction(db, cash[0].id);
      expect(await listTransactions(db, { source: 'Cash' })).toEqual([]);
    });

    it('guesses a category from the merchant until one is chosen, then applies it to the merchant', async () => {
      await ingestSms(db, BML_SMS.replace('STOCKMAN', 'SUPERMART'), RECEIVED_AT);
      await ingestSms(db, BML_SMS.replace('STOCKMAN', 'SUPERMART').replace('19:00:21', '20:00:00'), RECEIVED_AT);
      const [latest] = await listTransactions(db);
      expect(latest.category).toBe('groceries');

      await setTransactionCategory(db, latest.id, 'shopping');

      expect((await listTransactions(db)).map((t) => t.category)).toEqual(['shopping', 'shopping']);
    });

    it('files transfers under Transfers unless told otherwise, one at a time', async () => {
      await ingestSms(db, 'BML Internet Banking: Your One Time Password is 566302. Do not share your OTP.', RECEIVED_AT);
      const [otp] = await listUnrecognizedSms(db);
      await logTransfer(db, otp.id, { recipient: 'Ali', currency: 'MVR', amountMinor: 100 });
      const [transfer] = await listTransactions(db);
      expect(transfer.category).toBe('transfers');

      await setTransactionCategory(db, transfer.id, 'food');
      expect((await listTransactions(db))[0].category).toBe('food');
    });
  });

  it('deletes a transaction for good, so reparsing does not bring it back', async () => {
    await ingestSms(db, BML_SMS, RECEIVED_AT);
    const [stored] = await listTransactions(db);

    await deleteTransaction(db, stored.id);
    await reparseUnrecognizedSms(db);

    expect(await loadTransactionsOverview(db)).toMatchObject({ transactions: [], unreadableSmsCount: 0 });
  });

  describe('scan to pay', () => {
    const PASSWORD_SMS = 'BML Internet Banking: Your One Time Password is 566302. Do not share your OTP.';
    const secondsAfter = (seconds: number) => new Date(RECEIVED_AT.getTime() + seconds * 1000);

    it('drops the password SMS when a BML purchase follows within 12 seconds', async () => {
      await ingestSms(db, PASSWORD_SMS, RECEIVED_AT);
      await ingestSms(db, BML_SMS, secondsAfter(12));

      expect(await loadTransactionsOverview(db)).toMatchObject({
        transactions: [{ merchant: 'STOCKMAN' }],
        possibleTransferCount: 0,
      });
    });

    it('keeps the password SMS as a possible transfer when the purchase comes later', async () => {
      await ingestSms(db, PASSWORD_SMS, RECEIVED_AT);
      await ingestSms(db, BML_SMS, secondsAfter(13));

      expect(await loadTransactionsOverview(db)).toMatchObject({ possibleTransferCount: 1 });
    });

    it('keeps the password SMS when the purchase is from another bank', async () => {
      await ingestSms(db, PASSWORD_SMS, RECEIVED_AT);
      await ingestSms(db, MIB_SMS, secondsAfter(5));

      expect(await loadTransactionsOverview(db)).toMatchObject({ possibleTransferCount: 1 });
    });

    it('keeps a transfer already logged from the password SMS', async () => {
      await ingestSms(db, PASSWORD_SMS, RECEIVED_AT);
      const [otp] = await listUnrecognizedSms(db);
      await logTransfer(db, otp.id, { recipient: 'Ali', currency: 'MVR', amountMinor: 100 });
      await ingestSms(db, BML_SMS, secondsAfter(5));

      expect((await listTransactions(db)).map((t) => t.kind).sort()).toEqual(['card', 'transfer']);
    });
  });

  describe('card purchase while the password was valid', () => {
    const PASSWORD_EXPIRING_19_02 =
      'BML Internet Banking: Your One Time Password is 338447. It will expire after use or after 21/11/2026 19:02:00 MVT. Do not share your OTP.';
    const PASSWORD_WITHOUT_EXPIRY = 'BML Internet Banking: Your One Time Password is 566302. Do not share your OTP.';
    const BML_SMS_AT = (time: string) =>
      `Transaction from 2207 on 21/11/26 at ${time} for MVR860.00 at UPDATE was processed. Reference No:r${time}, Approval Code:a.`;
    // Logged after the 12-second scan-to-pay window, so the password SMS stays.
    const PURCHASE_LOGGED_AT = new Date(RECEIVED_AT.getTime() + 60_000);

    async function nearbyPurchaseTimes(passwordSms: string, purchaseTimes: string[]) {
      await ingestSms(db, passwordSms, RECEIVED_AT);
      for (const time of purchaseTimes) await ingestSms(db, BML_SMS_AT(time), PURCHASE_LOGGED_AT);
      const [transfer] = await listSmsToReview(db);
      return transfer.nearbyCardPurchase?.occurredAt ?? null;
    }

    it('links the first BML purchase in the 2 minutes before the stated expiry', async () => {
      await ingestSms(db, MIB_SMS, PURCHASE_LOGGED_AT);
      expect(await nearbyPurchaseTimes(PASSWORD_EXPIRING_19_02, ['19:01:30', '19:00:10'])).toBe(
        '2026-11-21T19:00:10+05:00',
      );
    });

    it('ignores purchases before the password was issued or after it expired', async () => {
      expect(await nearbyPurchaseTimes(PASSWORD_EXPIRING_19_02, ['18:59:59', '19:02:01'])).toBeNull();
    });

    it('counts from when the password was logged if the SMS states no expiry', async () => {
      expect(await nearbyPurchaseTimes(PASSWORD_WITHOUT_EXPIRY, ['19:02:30'])).toBe('2026-11-21T19:02:30+05:00');
    });

    it('shows when the password was issued, not when it was logged', async () => {
      await ingestSms(db, PASSWORD_EXPIRING_19_02, RECEIVED_AT);
      const [transfer] = await listSmsToReview(db);
      expect(transfer.passwordIssuedAt).toBe('2026-11-21T14:00:00.000Z');
    });

    it('dates a logged transfer from the password SMS', async () => {
      await ingestSms(db, PASSWORD_EXPIRING_19_02, RECEIVED_AT);
      const [otp] = await listUnrecognizedSms(db);
      await logTransfer(db, otp.id, { recipient: 'Ali', currency: 'MVR', amountMinor: 100 });

      expect(await listTransactions(db)).toMatchObject([{ kind: 'transfer', occurredAt: '2026-11-21T19:00:00+05:00' }]);
    });

    it('leaves unreadable SMS unlinked', async () => {
      await ingestSms(db, 'Your OTP is 123456', RECEIVED_AT);
      await ingestSms(db, BML_SMS, RECEIVED_AT);

      const [unreadable] = await listSmsToReview(db);
      expect(unreadable.nearbyCardPurchase).toBeNull();
    });
  });

  describe('card payment password', () => {
    const CARD_PASSWORD_SMS =
      'Your One Time Password is 340421 for transaction MVR 1312.46 at STELCO. It will expire after 02/12/2026 10:35:25 MVT. Do not share your OTP';
    const PASSWORD_LOGGED_AT = new Date('2026-12-02T05:33:29Z');
    const stelcoPurchase = (time: string, amount = '1312.46') =>
      `Transaction from 2207 on 02/12/26 at ${time} for MVR${amount} at STELCO was processed. Reference No:r, Approval Code:a.`;
    const secondsLater = (seconds: number) => new Date(PASSWORD_LOGGED_AT.getTime() + seconds * 1000);

    it('drops the password when its purchase follows', async () => {
      await ingestSms(db, CARD_PASSWORD_SMS, PASSWORD_LOGGED_AT);
      await ingestSms(db, stelcoPurchase('10:33:34'), secondsLater(9));

      expect(await loadTransactionsOverview(db)).toMatchObject({ missedPurchaseCount: 0, unreadableSmsCount: 0 });
      expect(await listUnrecognizedSms(db)).toEqual([]);
    });

    it('drops the password when its purchase was logged first', async () => {
      await ingestSms(db, stelcoPurchase('10:33:34'), PASSWORD_LOGGED_AT);
      await ingestSms(db, CARD_PASSWORD_SMS, secondsLater(9));

      expect(await listUnrecognizedSms(db)).toEqual([]);
    });

    it('drops passwords already waiting when the app reparses on launch', async () => {
      await ingestSms(db, CARD_PASSWORD_SMS, PASSWORD_LOGGED_AT, recognizeNothing);
      await ingestSms(db, stelcoPurchase('10:33:34'), secondsLater(9), recognizeNothing);

      await reparseUnrecognizedSms(db);

      expect(await listUnrecognizedSms(db)).toEqual([]);
    });

    it('keeps the password as a possible missed purchase without a matching purchase', async () => {
      await ingestSms(db, CARD_PASSWORD_SMS, PASSWORD_LOGGED_AT);
      await ingestSms(db, stelcoPurchase('10:33:34', '1312.47'), secondsLater(9));
      await ingestSms(db, stelcoPurchase('10:35:26'), secondsLater(120));

      expect(await loadTransactionsOverview(db)).toMatchObject({ missedPurchaseCount: 1, unreadableSmsCount: 0 });
      const [missed] = await listSmsToReview(db);
      expect(missed).toMatchObject({
        cardPassword: { currency: 'MVR', amountMinor: 131246, merchant: 'STELCO' },
        passwordIssuedAt: '2026-12-02T05:33:25.000Z',
        nearbyCardPurchase: null,
      });
    });

    it('logs a missed purchase from the password, dated when it was issued', async () => {
      await ingestSms(db, CARD_PASSWORD_SMS, PASSWORD_LOGGED_AT);
      const [missed] = await listUnrecognizedSms(db);

      await logMissedPurchase(db, missed.id);

      expect(await listUnrecognizedSms(db)).toEqual([]);
      const [purchase] = await listTransactions(db);
      expect(purchase).toMatchObject({
        kind: 'card',
        bank: 'BML',
        occurredAt: '2026-12-02T10:33:25+05:00',
        currency: 'MVR',
        amountMinor: 131246,
        merchant: 'STELCO',
        cardLast4: undefined,
        approvalCode: undefined,
      });
      expect(await getTransactionDetail(db, purchase.id)).toMatchObject({ smsBody: CARD_PASSWORD_SMS });
    });

    it('completes a purchase logged from its password when the purchase SMS comes late, keeping its lending', async () => {
      await ingestSms(db, CARD_PASSWORD_SMS, PASSWORD_LOGGED_AT);
      const [missed] = await listUnrecognizedSms(db);
      await logMissedPurchase(db, missed.id);
      const [fromPassword] = await listTransactions(db);
      await markAsLent(db, fromPassword.id);

      await ingestSms(db, stelcoPurchase('10:33:34'), secondsLater(600));

      const [purchase, ...others] = await listTransactions(db);
      expect(others).toEqual([]);
      expect(purchase).toMatchObject({
        id: fromPassword.id,
        occurredAt: '2026-12-02T10:33:34+05:00',
        cardLast4: '2207',
        approvalCode: 'a',
        lending: { owedMinor: 131246 },
      });
      expect(await getTransactionDetail(db, purchase.id)).toMatchObject({ smsBody: stelcoPurchase('10:33:34') });
      expect(await listUnrecognizedSms(db)).toEqual([]);
    });

    it('logs a separate purchase of the same amount made after the password expired', async () => {
      await ingestSms(db, CARD_PASSWORD_SMS, PASSWORD_LOGGED_AT);
      const [missed] = await listUnrecognizedSms(db);
      await logMissedPurchase(db, missed.id);

      await ingestSms(db, stelcoPurchase('10:40:00'), secondsLater(600));

      expect(await listTransactions(db)).toHaveLength(2);
    });

    it('refuses to log a purchase from an SMS that is not a card payment password', async () => {
      await ingestSms(db, 'Your OTP is 123456', PASSWORD_LOGGED_AT);
      const [sms] = await listUnrecognizedSms(db);

      await expect(logMissedPurchase(db, sms.id)).rejects.toThrow('no longer waiting');
    });

    it('matches an MIB purchase stated to the minute', async () => {
      const mibPassword = CARD_PASSWORD_SMS.replace('1312.46', '245.00').replace('10:35:25', '11:58:30');
      await ingestSms(db, mibPassword, PASSWORD_LOGGED_AT);
      await ingestSms(
        db,
        'Your POS PURCHASE from ***7959 for 245.00 MVR at STELCO, MV on 02.12.26 11:56 was processed successfully. Approval Code: x',
        secondsLater(9),
      );

      expect(await listUnrecognizedSms(db)).toEqual([]);
    });
  });

  describe('pasted SMS', () => {
    it('logs a pasted purchase', async () => {
      expect(await logPastedSms(db, `  ${BML_SMS}\n`, RECEIVED_AT)).toBe('logged');
      expect((await listTransactions(db)).map((t) => t.merchant)).toEqual(['STOCKMAN']);
    });

    it('reports a purchase that is already logged', async () => {
      await ingestSms(db, BML_SMS, RECEIVED_AT);

      expect(await logPastedSms(db, BML_SMS, RECEIVED_AT)).toBe('already-logged');
      expect(await listTransactions(db)).toHaveLength(1);
    });

    it('refuses text that is not a purchase without storing it', async () => {
      expect(await logPastedSms(db, 'BML Internet Banking: Your One Time Password is 566302.', RECEIVED_AT)).toBe(
        'unrecognized',
      );
      expect(await listUnrecognizedSms(db)).toEqual([]);
    });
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

  describe('transfer slips', () => {
    const SLIP = {
      bank: 'BML' as const,
      merchant: 'Aisha Rasheed',
      currency: 'MVR',
      amountMinor: 100,
      category: 'transfers' as const,
      isSelfTransfer: false,
      occurredAt: new Date('2026-11-21T14:01:00Z'),
      slipText: 'To: Aisha Rasheed',
      slip: { occurredAt: '2026-11-21T19:01:00+05:00', references: ['TRF1'] },
    };
    const PASSWORD_SMS =
      'BML Internet Banking: Your One Time Password is 338447. It will expire after use or after 21/11/2026 19:02:00 MVT. Do not share your OTP.';

    it('logs a transfer from a slip without any SMS and keeps the slip text', async () => {
      await logSlipTransfer(db, SLIP);
      const [transfer] = await listTransactions(db);

      expect(transfer).toMatchObject({
        kind: 'transfer',
        bank: 'BML',
        merchant: 'Aisha Rasheed',
        amountMinor: 100,
        occurredAt: '2026-11-21T19:01:00+05:00',
        category: 'transfers',
      });
      expect(await getTransactionDetail(db, transfer.id)).toMatchObject({ smsBody: null, slipText: 'To: Aisha Rasheed' });
    });

    it('takes over the password SMS waiting to be logged as that transfer', async () => {
      await ingestSms(db, PASSWORD_SMS, new Date('2026-11-21T14:00:10Z'));

      await logSlipTransfer(db, SLIP);

      expect(await listUnrecognizedSms(db)).toEqual([]);
      const [transfer] = await listTransactions(db);
      expect(await getTransactionDetail(db, transfer.id)).toMatchObject({ smsBody: PASSWORD_SMS });
    });

    it('leaves a password SMS alone when the slip is from outside its two minutes', async () => {
      await ingestSms(db, PASSWORD_SMS, new Date('2026-11-21T14:00:10Z'));

      await logSlipTransfer(db, {
        ...SLIP,
        occurredAt: new Date('2026-11-21T14:10:00Z'),
        slip: { occurredAt: '2026-11-21T19:10:00+05:00', references: ['TRF1'] },
      });

      expect(await listUnrecognizedSms(db)).toHaveLength(1);
    });

    it('finds a transfer already logged by the same id or by amount and time', async () => {
      await ingestSms(db, PASSWORD_SMS, new Date('2026-11-21T14:00:10Z'));
      const [waiting] = await listUnrecognizedSms(db);
      await logTransfer(db, waiting.id, { recipient: 'Aisha', currency: 'MVR', amountMinor: 100 });
      const slip = { bank: 'BML' as const, currency: 'MVR', amountMinor: 100, references: ['TRF9'] };

      expect(await findTransferLikeSlip(db, { ...slip, occurredAt: '2026-11-21T19:02:30+05:00' })).toMatchObject({
        merchant: 'Aisha',
      });
      expect(await findTransferLikeSlip(db, { ...slip, occurredAt: '2026-11-21T19:30:00+05:00' })).toBeNull();
      expect(
        await findTransferLikeSlip(db, { ...slip, amountMinor: 200, occurredAt: '2026-11-21T19:01:00+05:00' }),
      ).toBeNull();

      await logSlipTransfer(db, {
        ...SLIP,
        occurredAt: new Date('2026-11-25T10:00:00Z'),
        slip: { occurredAt: '2026-11-25T15:00:00+05:00', references: ['TRF9'] },
      });
      expect(
        await findTransferLikeSlip(db, { ...slip, amountMinor: 999, occurredAt: '2026-11-01T10:00:00+05:00' }),
      ).toMatchObject({ merchant: 'Aisha Rasheed' });
    });
  });

  describe('MIB transfer SMS', () => {
    const TRANSFER_SMS =
      'Fund Transfer from your account 90103***91000 for MVR 1.00 was processed on 04/12/2026 18:08:29. Ref. no. 123-456';
    const SMS_AT = new Date('2026-12-04T13:08:35Z');
    const SLIP = {
      bank: 'MIB' as const,
      merchant: 'Hussain Ali',
      currency: 'MVR',
      amountMinor: 100,
      category: 'transfers' as const,
      isSelfTransfer: false,
      occurredAt: new Date('2026-12-04T13:08:00Z'),
      slipText: 'To: Hussain Ali',
      slip: { occurredAt: '2026-12-04T18:08:00+05:00', references: ['1034567851'] },
    };

    it('logs the transfer, unnamed until you add who received it', async () => {
      await ingestSms(db, TRANSFER_SMS, SMS_AT);

      expect(await listTransactions(db)).toMatchObject([
        { kind: 'transfer', bank: 'MIB', merchant: 'MIB transfer', amountMinor: 100, category: 'transfers' },
      ]);
      expect(await listUnrecognizedSms(db)).toEqual([]);
    });

    it('names the texted transfer from a slip pasted later, without a second transaction', async () => {
      await ingestSms(db, TRANSFER_SMS, SMS_AT);
      expect(await findTransferLikeSlip(db, { ...SLIP, occurredAt: '2026-12-04T18:08:00+05:00', references: [] })).toBeNull();

      await logSlipTransfer(db, SLIP);

      const [transfer, ...others] = await listTransactions(db);
      expect(others).toEqual([]);
      expect(transfer).toMatchObject({ merchant: 'Hussain Ali', occurredAt: '2026-12-04T18:08:29+05:00' });
      expect(await getTransactionDetail(db, transfer.id)).toMatchObject({ smsBody: TRANSFER_SMS, slipText: 'To: Hussain Ali' });
    });

    it('joins an SMS that arrives after its slip was pasted', async () => {
      await logSlipTransfer(db, SLIP);

      await ingestSms(db, TRANSFER_SMS, SMS_AT);

      const [transfer, ...others] = await listTransactions(db);
      expect(others).toEqual([]);
      expect(transfer).toMatchObject({ merchant: 'Hussain Ali', occurredAt: '2026-12-04T18:08:29+05:00' });
      expect(await getTransactionDetail(db, transfer.id)).toMatchObject({ smsBody: TRANSFER_SMS });
    });

    it('marks the texted transfer as a self transfer when the slip says so', async () => {
      await ingestSms(db, TRANSFER_SMS, SMS_AT);

      await logSlipTransfer(db, { ...SLIP, isSelfTransfer: true });

      expect(await listTransactions(db)).toMatchObject([{ merchant: 'Hussain Ali', isSelfTransfer: true }]);
    });

    it('keeps the category you gave the texted transfer when a slip names it without picking one', async () => {
      await ingestSms(db, TRANSFER_SMS, SMS_AT);
      const [texted] = await listTransactions(db);
      await setTransactionCategory(db, texted.id, 'bills');

      await logSlipTransfer(db, { ...SLIP, category: null });

      expect(await listTransactions(db)).toMatchObject([{ merchant: 'Hussain Ali', category: 'bills' }]);
    });

    it('matches the texted transfer by the slip’s time even when the review sheet’s time was changed', async () => {
      await ingestSms(db, TRANSFER_SMS, SMS_AT);

      await logSlipTransfer(db, { ...SLIP, occurredAt: new Date('2026-12-04T13:20:00Z') });

      const [transfer, ...others] = await listTransactions(db);
      expect(others).toEqual([]);
      expect(transfer).toMatchObject({ merchant: 'Hussain Ali' });
    });

    it('keeps a lending you marked when a slip says the transfer went to your own account', async () => {
      await ingestSms(db, TRANSFER_SMS, SMS_AT);
      const [texted] = await listTransactions(db);
      await markAsLent(db, texted.id);

      await logSlipTransfer(db, { ...SLIP, isSelfTransfer: true });

      expect(await listTransactions(db)).toMatchObject([
        { merchant: 'Hussain Ali', isSelfTransfer: false, lending: { owedMinor: 100 } },
      ]);
    });

    it('keeps an unnamed transfer unnamed when only its amount is edited, so a later slip still names it', async () => {
      await ingestSms(db, TRANSFER_SMS, SMS_AT);
      const [texted] = await listTransactions(db);
      expect(texted).toMatchObject({ merchant: 'MIB transfer', isNamed: false });

      await editTransaction(db, texted.id, { merchant: '', currency: 'MVR', amountMinor: 100 });
      await logSlipTransfer(db, SLIP);

      const [transfer, ...others] = await listTransactions(db);
      expect(others).toEqual([]);
      expect(transfer).toMatchObject({ id: texted.id, merchant: 'Hussain Ali', isNamed: true });
    });

    it('makes a transfer a self transfer, dropping its lending, and back', async () => {
      await ingestSms(db, TRANSFER_SMS, SMS_AT);
      const [transfer] = await listTransactions(db);
      await markAsLent(db, transfer.id);

      await setSelfTransfer(db, transfer.id, true);
      expect(await listTransactions(db)).toMatchObject([{ isSelfTransfer: true, lending: null }]);

      await setSelfTransfer(db, transfer.id, false);
      expect(await listTransactions(db)).toMatchObject([{ isSelfTransfer: false }]);
    });

    it('refuses to mark a purchase as a self transfer', async () => {
      await ingestSms(db, BML_SMS, RECEIVED_AT);
      const [purchase] = await listTransactions(db);
      await expect(setSelfTransfer(db, purchase.id, true)).rejects.toThrow('Only transfers');
    });

    it('logs a pasted transfer SMS', async () => {
      expect(await logPastedSms(db, TRANSFER_SMS, SMS_AT)).toBe('logged');
    });

    it('drops MIB one-time passwords instead of asking you to review them', async () => {
      await ingestSms(db, 'Your FaisaMobile OTP is 123456\n\nPlease don’t share it with anybody.', SMS_AT);
      expect(await listUnrecognizedSms(db)).toEqual([]);
    });
  });

  it('keeps transactions, lendings and repayments when transfers can come from slips', async () => {
    const v7 = createInMemoryDatabase();
    await v7.execAsync('PRAGMA foreign_keys = ON;');
    for (const migration of MIGRATIONS.slice(0, 7)) await v7.execAsync(migration);
    await v7.execAsync('PRAGMA user_version = 7;');
    await v7.runAsync('INSERT INTO sms_messages (id, body, received_at) VALUES (1, ?, ?)', BML_SMS, RECEIVED_AT.toISOString());
    await reparseUnrecognizedSms(v7);
    await addCashTransaction(v7, { merchant: 'Ali', currency: 'MVR', amountMinor: 5000, category: 'food', occurredAt: RECEIVED_AT });
    await v7.runAsync('INSERT INTO loans (transaction_id) VALUES (1)');
    await v7.runAsync("INSERT INTO loan_returns (loan_id, returned_at, amount_minor) VALUES (1, '2026-11-23T14:00:00+05:00', 1000)");
    const before = await transactionRows(v7);

    await migrateDatabase(v7);

    expect(await transactionRows(v7)).toEqual(before);
    expect(before).toHaveLength(2);
    expect(await listTransactions(v7)).toMatchObject([{ isSelfTransfer: false }, { lending: { repaidMinor: 1000 } }]);
    expect(await listRepayments(v7, 1)).toHaveLength(1);
  });

  it('runs beforeMigrating once before pending migrations, only for a database that already has data', async () => {
    const beforeMigrating = vi.fn(async () => {});
    const fresh = createInMemoryDatabase();
    await migrateDatabase(fresh, { beforeMigrating });
    await migrateDatabase(fresh, { beforeMigrating });
    expect(beforeMigrating).not.toHaveBeenCalled();

    const older = createInMemoryDatabase();
    await older.execAsync(MIGRATIONS[0]);
    await older.execAsync('PRAGMA user_version = 1');
    const versionSeen: number[] = [];
    await migrateDatabase(older, {
      beforeMigrating: async () => {
        versionSeen.push((await older.getFirstAsync<{ user_version: number }>('PRAGMA user_version'))!.user_version);
      },
    });
    expect(versionSeen).toEqual([1]);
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
        category: 'other',
        lending: null,
        isSelfTransfer: false,
        hasSms: true,
        householdVisibility: null,
        householdRecordName: null,
      },
    ]);
  });

  it('keeps lendings and their repayments when card details become optional', async () => {
    const v5 = createInMemoryDatabase();
    await v5.execAsync('PRAGMA foreign_keys = ON;');
    for (const migration of MIGRATIONS.slice(0, 5)) await v5.execAsync(migration);
    await v5.execAsync(`
      PRAGMA user_version = 5;
      INSERT INTO sms_messages VALUES (1, 'sms', '2026-11-21T14:00:30.000Z');
      INSERT INTO transactions VALUES
        (7, 1, 'card', 'BML', '2207', '2026-11-21T19:00:21+05:00', 'MVR', 30000, 'STOCKMAN', NULL, 'x', 'y', 'food'),
        (8, NULL, 'cash', NULL, NULL, '2026-11-22T10:00:00+05:00', 'MVR', 5000, 'Ali', NULL, NULL, NULL, 'other');
    `);
    await v5.runAsync('INSERT INTO loans (transaction_id) VALUES (7)');
    await v5.runAsync("INSERT INTO loan_returns (loan_id, returned_at, amount_minor) VALUES (7, '2026-11-23T14:00:00+05:00', 1000)");
    const before = await transactionRows(v5);

    await migrateDatabase(v5);

    expect(await transactionRows(v5)).toEqual(before);
    expect((await listTransactions(v5)).find((t) => t.id === 7)).toMatchObject({
      category: 'food',
      lending: { repaidMinor: 1000 },
    });
    expect(await listRepayments(v5, 7)).toHaveLength(1);
    await deleteTransaction(v5, 7);
    expect(await v5.getFirstAsync('SELECT COUNT(*) AS n FROM lending_repayments')).toEqual({ n: 0 });
  });

  it('keeps every SMS and marks none as pasted when the pasted flag is added', async () => {
    const v6 = createInMemoryDatabase();
    await v6.execAsync('PRAGMA foreign_keys = ON;');
    for (const migration of MIGRATIONS.slice(0, 6)) await v6.execAsync(migration);
    await v6.execAsync('PRAGMA user_version = 6;');
    await v6.runAsync('INSERT INTO sms_messages VALUES (1, ?, ?)', BML_SMS, RECEIVED_AT.toISOString());
    await reparseUnrecognizedSms(v6);
    await v6.runAsync('INSERT INTO loans (transaction_id) VALUES (1)');
    const before = await transactionRows(v6);

    await migrateDatabase(v6);

    expect(await transactionRows(v6)).toEqual(before);
    expect(await listTransactions(v6)).toMatchObject([{ merchant: 'STOCKMAN', lending: { owedMinor: 30000 } }]);
    expect(await v6.getAllAsync('SELECT id, body, received_at, was_pasted FROM sms_messages')).toEqual([
      { id: 1, body: BML_SMS, received_at: RECEIVED_AT.toISOString(), was_pasted: 0 },
    ]);
  });

  it('renames loans to lendings and keeps every lending, repayment and cascade', async () => {
    const v9 = createInMemoryDatabase();
    await v9.execAsync('PRAGMA foreign_keys = ON;');
    for (const migration of MIGRATIONS.slice(0, 9)) await v9.execAsync(migration);
    await v9.execAsync('PRAGMA user_version = 9;');
    await v9.runAsync('INSERT INTO sms_messages VALUES (1, ?, ?, 0)', BML_SMS, RECEIVED_AT.toISOString());
    await reparseUnrecognizedSms(v9);
    await addCashTransaction(v9, { merchant: 'Ali', currency: 'MVR', amountMinor: 5000, category: 'food', occurredAt: RECEIVED_AT });
    await addCashTransaction(v9, { merchant: 'Sam', currency: 'USD', amountMinor: 2000, category: 'other', occurredAt: RECEIVED_AT });
    await v9.execAsync(`
      INSERT INTO loans (transaction_id) VALUES (1), (2), (3);
      INSERT INTO loan_returns (id, loan_id, returned_at, amount_minor) VALUES
        (1, 1, '2026-11-23T14:00:00+05:00', 1000),
        (2, 1, '2026-11-24T14:00:00+05:00', 2000),
        (3, 3, '2026-11-25T14:00:00+05:00', 2000);
    `);
    const transactionsBefore = await transactionRows(v9);
    const lendingsBefore = await v9.getAllAsync('SELECT transaction_id FROM loans ORDER BY transaction_id');
    const repaymentsBefore = await v9.getAllAsync(
      'SELECT id, loan_id AS lending_id, returned_at AS repaid_at, amount_minor FROM loan_returns ORDER BY id',
    );

    await migrateDatabase(v9);

    expect(await v9.getFirstAsync('PRAGMA user_version')).toEqual({ user_version: MIGRATIONS.length });
    expect(await transactionRows(v9)).toEqual(transactionsBefore);
    expect(await v9.getAllAsync('SELECT transaction_id FROM lendings ORDER BY transaction_id')).toEqual(lendingsBefore);
    expect(
      await v9.getAllAsync('SELECT id, lending_id, repaid_at, amount_minor FROM lending_repayments ORDER BY id'),
    ).toEqual(repaymentsBefore);
    expect(await v9.getAllAsync("SELECT name FROM sqlite_master WHERE name LIKE '%loan%'")).toEqual([]);
    expect(await v9.getAllAsync('PRAGMA foreign_key_check')).toEqual([]);
    expect(await listRepayments(v9, 1)).toHaveLength(2);
    expect((await listTransactions(v9)).find((t) => t.id === 3)).toMatchObject({ lending: { repaidMinor: 2000, owedMinor: 0 } });

    await deleteTransaction(v9, 1);
    expect(await v9.getAllAsync('SELECT lending_id FROM lending_repayments')).toEqual([{ lending_id: 3 }]);
    expect(await v9.getAllAsync('SELECT transaction_id FROM lendings ORDER BY transaction_id')).toEqual([
      { transaction_id: 2 },
      { transaction_id: 3 },
    ]);
  });

  it('adds the household columns and tables without touching existing transactions', async () => {
    const v10 = createInMemoryDatabase();
    await v10.execAsync('PRAGMA foreign_keys = ON;');
    for (const migration of MIGRATIONS.slice(0, 10)) await v10.execAsync(migration);
    await v10.execAsync('PRAGMA user_version = 10;');
    await v10.runAsync('INSERT INTO sms_messages VALUES (1, ?, ?, 0)', BML_SMS, RECEIVED_AT.toISOString());
    await reparseUnrecognizedSms(v10);
    await addCashTransaction(v10, { merchant: 'Ali', currency: 'MVR', amountMinor: 5000, category: 'food', occurredAt: RECEIVED_AT });
    await v10.execAsync('INSERT INTO lendings (transaction_id) VALUES (2)');
    const transactionsBefore = await transactionRows(v10);

    await migrateDatabase(v10);

    expect(await transactionRows(v10)).toEqual(transactionsBefore);
    expect(await v10.getAllAsync('SELECT household_visibility, household_record_name FROM transactions')).toEqual([
      { household_visibility: null, household_record_name: null },
      { household_visibility: null, household_record_name: null },
    ]);
    expect(await v10.getAllAsync('SELECT transaction_id FROM lendings')).toEqual([{ transaction_id: 2 }]);
    expect(await v10.getAllAsync("SELECT name FROM sqlite_master WHERE type = 'table' AND name LIKE 'household%' ORDER BY name")).toEqual([
      { name: 'household' },
      { name: 'household_entries' },
      { name: 'household_members' },
      { name: 'household_ratios' },
    ]);
    expect(await v10.getAllAsync('PRAGMA foreign_key_check')).toEqual([]);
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
