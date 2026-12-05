import { beforeEach, describe, expect, it } from 'vitest';

import { migrateDatabase, type Database } from './database';
import { createInMemoryDatabase } from './in-memory-database';
import { addLoanReturn, deleteLoanReturn, listLoanReturns, markAsLoan, unmarkLoan } from './loan-store';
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

describe('loan store', () => {
  let db: Database;
  let loanId: number;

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
    loanId = (await listTransactions(db))[0].id;
  });

  const loanOf = async () => (await listTransactions(db))[0].loan;

  it('leaves transactions unmarked by default', async () => {
    expect(await loanOf()).toBeNull();
  });

  it('tracks what is still owed as returns come in, oldest first', async () => {
    await markAsLoan(db, loanId);
    expect(await loanOf()).toEqual({ returnedMinor: 0, owedMinor: 50000, lastReturnedAt: null });

    await addLoanReturn(db, loanId, { amountMinor: 5000, returnedAt: new Date('2026-12-03T09:00:00Z') });
    await addLoanReturn(db, loanId, { amountMinor: 15000, returnedAt: new Date('2026-12-02T09:00:00Z') });

    expect(await loanOf()).toEqual({
      returnedMinor: 20000,
      owedMinor: 30000,
      lastReturnedAt: '2026-12-03T14:00:00+05:00',
    });
    expect((await listLoanReturns(db, loanId)).map((r) => r.amountMinor)).toEqual([15000, 5000]);
  });

  it('keeps counting the loan as spending', async () => {
    await markAsLoan(db, loanId);
    await addLoanReturn(db, loanId, { amountMinor: 50000, returnedAt: LENT_AT });

    expect((await listTransactions(db)).map((t) => t.amountMinor)).toEqual([50000]);
  });

  it('refuses a return without a loan', async () => {
    await expect(addLoanReturn(db, loanId, { amountMinor: 100, returnedAt: LENT_AT })).rejects.toThrow(
      'no longer exists',
    );
  });

  it('refuses a return larger than what is owed', async () => {
    await markAsLoan(db, loanId);
    await addLoanReturn(db, loanId, { amountMinor: 40000, returnedAt: LENT_AT });

    await expect(addLoanReturn(db, loanId, { amountMinor: 10001, returnedAt: LENT_AT })).rejects.toThrow(
      'more than the 100.00 still owed',
    );
  });

  it('refuses to make a self transfer a loan', async () => {
    await ingestSms(db, MIB_TRANSFER_SMS, LENT_AT);
    const transfer = (await listTransactions(db)).find((t) => t.kind === 'transfer')!;
    await setSelfTransfer(db, transfer.id, true);

    await expect(markAsLoan(db, transfer.id)).rejects.toThrow('can’t be a loan');
    expect((await listTransactions(db, { onlyLoans: true })).map((t) => t.id)).not.toContain(transfer.id);
  });

  it('totals owed loans per currency, so foreign loans can be converted', async () => {
    await markAsLoan(db, loanId);
    await addCashTransaction(db, { merchant: 'Sam', currency: 'USD', amountMinor: 10000, category: 'other', occurredAt: LENT_AT });
    await markAsLoan(db, (await listTransactions(db)).find((t) => t.merchant === 'Sam')!.id);

    const { owedLoans } = await loadTransactionsOverview(db);
    expect(owedLoans.count).toBe(2);
    expect(owedLoans.owedTotals).toEqual(
      expect.arrayContaining([
        { currency: 'MVR', amountMinor: 50000 },
        { currency: 'USD', amountMinor: 10000 },
      ]),
    );
  });

  it('counts only loans with money still owed', async () => {
    await markAsLoan(db, loanId);
    await addCashTransaction(db, { merchant: 'Hassan', currency: 'MVR', amountMinor: 2000, category: 'other', occurredAt: LENT_AT });
    const repaidId = (await listTransactions(db)).find((t) => t.merchant === 'Hassan')!.id;
    await markAsLoan(db, repaidId);
    await addLoanReturn(db, repaidId, { amountMinor: 2000, returnedAt: LENT_AT });

    expect((await loadTransactionsOverview(db)).owedLoans).toEqual({
      count: 1,
      owedTotals: [{ currency: 'MVR', amountMinor: 50000 }],
    });
    expect((await listTransactions(db, { onlyLoans: true })).map((t) => t.merchant)).toEqual(['Hassan', 'Ali']);
  });

  it('deletes a single return', async () => {
    await markAsLoan(db, loanId);
    await addLoanReturn(db, loanId, { amountMinor: 1000, returnedAt: LENT_AT });
    const [loanReturn] = await listLoanReturns(db, loanId);

    await deleteLoanReturn(db, loanReturn.id);

    expect(await loanOf()).toMatchObject({ owedMinor: 50000 });
  });

  it('drops the returns when the loan is unmarked or its transaction deleted', async () => {
    await markAsLoan(db, loanId);
    await addLoanReturn(db, loanId, { amountMinor: 1000, returnedAt: LENT_AT });
    await unmarkLoan(db, loanId);
    expect(await loanOf()).toBeNull();
    expect(await listLoanReturns(db, loanId)).toEqual([]);

    await markAsLoan(db, loanId);
    await addLoanReturn(db, loanId, { amountMinor: 1000, returnedAt: LENT_AT });
    await deleteTransaction(db, loanId);
    expect(await db.getFirstAsync('SELECT 1 FROM loan_returns')).toBeNull();
  });
});
