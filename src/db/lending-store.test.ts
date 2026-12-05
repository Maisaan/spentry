import { beforeEach, describe, expect, it } from 'vitest';

import { migrateDatabase, type Database } from './database';
import { createInMemoryDatabase } from './in-memory-database';
import { addRepayment, deleteRepayment, listRepayments, markAsLent, unmarkLent } from './lending-store';
import {
  addCashTransaction,
  deleteTransaction,
  ingestSms,
  listTransactions,
  loadTransactionsOverview,
  setSelfTransfer,
} from './sms-store';

const LENT_AT = new Date('2026-12-01T05:00:00Z');
const MIB_TRANSFER_SMS =
  'Fund Transfer from your account 90103***91000 for MVR 1.00 was processed on 01/12/2026 10:00:00. Ref. no. 123-456';

describe('lending store', () => {
  let db: Database;
  let lendingId: number;

  beforeEach(async () => {
    db = createInMemoryDatabase();
    await migrateDatabase(db);
    await addCashTransaction(db, {
      merchant: 'Ali',
      currency: 'MVR',
      amountMinor: 50000,
      category: 'transfers',
      occurredAt: LENT_AT,
    });
    lendingId = (await listTransactions(db))[0].id;
  });

  const lendingOf = async () => (await listTransactions(db))[0].lending;

  it('leaves transactions unmarked by default', async () => {
    expect(await lendingOf()).toBeNull();
  });

  it('tracks what is still owed as repayments come in, oldest first', async () => {
    await markAsLent(db, lendingId);
    expect(await lendingOf()).toEqual({ repaidMinor: 0, owedMinor: 50000, lastRepaidAt: null });

    await addRepayment(db, lendingId, { amountMinor: 5000, repaidAt: new Date('2026-12-03T09:00:00Z') });
    await addRepayment(db, lendingId, { amountMinor: 15000, repaidAt: new Date('2026-12-02T09:00:00Z') });

    expect(await lendingOf()).toEqual({
      repaidMinor: 20000,
      owedMinor: 30000,
      lastRepaidAt: '2026-12-03T14:00:00+05:00',
    });
    expect((await listRepayments(db, lendingId)).map((r) => r.amountMinor)).toEqual([15000, 5000]);
  });

  it('keeps counting the lending as spending', async () => {
    await markAsLent(db, lendingId);
    await addRepayment(db, lendingId, { amountMinor: 50000, repaidAt: LENT_AT });

    expect((await listTransactions(db)).map((t) => t.amountMinor)).toEqual([50000]);
  });

  it('refuses a repayment without a lending', async () => {
    await expect(addRepayment(db, lendingId, { amountMinor: 100, repaidAt: LENT_AT })).rejects.toThrow(
      'no longer exists',
    );
  });

  it('refuses a repayment larger than what is owed', async () => {
    await markAsLent(db, lendingId);
    await addRepayment(db, lendingId, { amountMinor: 40000, repaidAt: LENT_AT });

    await expect(addRepayment(db, lendingId, { amountMinor: 10001, repaidAt: LENT_AT })).rejects.toThrow(
      'more than the 100.00 still owed',
    );
  });

  it('refuses to make a self transfer a lending', async () => {
    await ingestSms(db, MIB_TRANSFER_SMS, LENT_AT);
    const transfer = (await listTransactions(db)).find((t) => t.kind === 'transfer')!;
    await setSelfTransfer(db, transfer.id, true);

    await expect(markAsLent(db, transfer.id)).rejects.toThrow('can’t be marked as lent');
    expect((await listTransactions(db, { onlyLending: true })).map((t) => t.id)).not.toContain(transfer.id);
  });

  it('totals owed lendings per currency, so foreign lendings can be converted', async () => {
    await markAsLent(db, lendingId);
    await addCashTransaction(db, { merchant: 'Sam', currency: 'USD', amountMinor: 10000, category: 'other', occurredAt: LENT_AT });
    await markAsLent(db, (await listTransactions(db)).find((t) => t.merchant === 'Sam')!.id);

    const { owedLending } = await loadTransactionsOverview(db);
    expect(owedLending.count).toBe(2);
    expect(owedLending.owedTotals).toEqual(
      expect.arrayContaining([
        { currency: 'MVR', amountMinor: 50000 },
        { currency: 'USD', amountMinor: 10000 },
      ]),
    );
  });

  it('counts only lendings with money still owed', async () => {
    await markAsLent(db, lendingId);
    await addCashTransaction(db, { merchant: 'Hassan', currency: 'MVR', amountMinor: 2000, category: 'other', occurredAt: LENT_AT });
    const repaidId = (await listTransactions(db)).find((t) => t.merchant === 'Hassan')!.id;
    await markAsLent(db, repaidId);
    await addRepayment(db, repaidId, { amountMinor: 2000, repaidAt: LENT_AT });

    expect((await loadTransactionsOverview(db)).owedLending).toEqual({
      count: 1,
      owedTotals: [{ currency: 'MVR', amountMinor: 50000 }],
    });
    expect((await listTransactions(db, { onlyLending: true })).map((t) => t.merchant)).toEqual(['Hassan', 'Ali']);
  });

  it('deletes a single repayment', async () => {
    await markAsLent(db, lendingId);
    await addRepayment(db, lendingId, { amountMinor: 1000, repaidAt: LENT_AT });
    const [repayment] = await listRepayments(db, lendingId);

    await deleteRepayment(db, repayment.id);

    expect(await lendingOf()).toMatchObject({ owedMinor: 50000 });
  });

  it('drops the repayments when the lending is unmarked or its transaction deleted', async () => {
    await markAsLent(db, lendingId);
    await addRepayment(db, lendingId, { amountMinor: 1000, repaidAt: LENT_AT });
    await unmarkLent(db, lendingId);
    expect(await lendingOf()).toBeNull();
    expect(await listRepayments(db, lendingId)).toEqual([]);

    await markAsLent(db, lendingId);
    await addRepayment(db, lendingId, { amountMinor: 1000, repaidAt: LENT_AT });
    await deleteTransaction(db, lendingId);
    expect(await db.getFirstAsync('SELECT 1 FROM lending_repayments')).toBeNull();
  });
});
