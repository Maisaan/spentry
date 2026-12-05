import { maldivesIsoTimestamp } from '@/transactions/calendar';
import { formatMoney } from '@/transactions/money';

import { writeTransaction, type Database } from './database';

export type LoanReturn = { id: number; returnedAt: string; amountMinor: number };

export async function markAsLoan(db: Database, transactionId: number): Promise<void> {
  await writeTransaction(db, async () => {
    const transaction = await db.getFirstAsync<{ isSelfTransfer: number }>(
      'SELECT is_self_transfer AS isSelfTransfer FROM transactions WHERE id = ?',
      transactionId,
    );
    if (!transaction) throw new Error('That transaction no longer exists.');
    if (transaction.isSelfTransfer) throw new Error('A self transfer can’t be a loan.');
    await db.runAsync('INSERT INTO loans (transaction_id) VALUES (?) ON CONFLICT DO NOTHING', transactionId);
  });
}

/** Its returns go with it. */
export async function unmarkLoan(db: Database, transactionId: number): Promise<void> {
  await writeTransaction(db, async () => {
    await db.runAsync('DELETE FROM loans WHERE transaction_id = ?', transactionId);
  });
}

export async function addLoanReturn(
  db: Database,
  loanId: number,
  entry: { amountMinor: number; returnedAt: Date },
): Promise<void> {
  await writeTransaction(db, async () => {
    const loan = await db.getFirstAsync<{ currency: string; owedMinor: number }>(
      `SELECT t.currency,
              t.amount_minor - COALESCE((SELECT SUM(amount_minor) FROM loan_returns WHERE loan_id = l.transaction_id), 0)
                AS owedMinor
       FROM loans l JOIN transactions t ON t.id = l.transaction_id
       WHERE l.transaction_id = ?`,
      loanId,
    );
    if (!loan) throw new Error('That loan no longer exists.');
    if (entry.amountMinor > loan.owedMinor) {
      const owed = formatMoney({ currency: loan.currency, amountMinor: Math.max(0, loan.owedMinor) });
      throw new Error(`That’s more than the ${owed} still owed.`);
    }
    await db.runAsync(
      'INSERT INTO loan_returns (loan_id, returned_at, amount_minor) VALUES (?, ?, ?)',
      loanId,
      maldivesIsoTimestamp(entry.returnedAt),
      entry.amountMinor,
    );
  });
}

export async function deleteLoanReturn(db: Database, returnId: number): Promise<void> {
  await writeTransaction(db, async () => {
    await db.runAsync('DELETE FROM loan_returns WHERE id = ?', returnId);
  });
}

export async function listLoanReturns(db: Database, loanId: number): Promise<LoanReturn[]> {
  return db.getAllAsync<LoanReturn>(
    `SELECT id, returned_at AS returnedAt, amount_minor AS amountMinor
     FROM loan_returns WHERE loan_id = ? ORDER BY returned_at, id`,
    loanId,
  );
}
