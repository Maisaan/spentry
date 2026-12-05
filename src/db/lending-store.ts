import { maldivesIsoTimestamp } from '@/transactions/calendar';
import { formatMoney } from '@/transactions/money';

import { writeTransaction, type Database } from './database';

export type Repayment = { id: number; repaidAt: string; amountMinor: number };

export async function markAsLent(db: Database, transactionId: number): Promise<void> {
  await writeTransaction(db, async () => {
    const transaction = await db.getFirstAsync<{ isSelfTransfer: number }>(
      'SELECT is_self_transfer AS isSelfTransfer FROM transactions WHERE id = ?',
      transactionId,
    );
    if (!transaction) throw new Error('That transaction no longer exists.');
    if (transaction.isSelfTransfer) throw new Error('A self transfer can’t be marked as lent.');
    await db.runAsync('INSERT INTO lendings (transaction_id) VALUES (?) ON CONFLICT DO NOTHING', transactionId);
  });
}

/** Its repayments go with it. */
export async function unmarkLent(db: Database, transactionId: number): Promise<void> {
  await writeTransaction(db, async () => {
    await db.runAsync('DELETE FROM lendings WHERE transaction_id = ?', transactionId);
  });
}

export async function addRepayment(
  db: Database,
  lendingId: number,
  entry: { amountMinor: number; repaidAt: Date },
): Promise<void> {
  await writeTransaction(db, async () => {
    const lending = await db.getFirstAsync<{ currency: string; owedMinor: number }>(
      `SELECT t.currency,
              t.amount_minor - COALESCE((SELECT SUM(amount_minor) FROM lending_repayments WHERE lending_id = l.transaction_id), 0)
                AS owedMinor
       FROM lendings l JOIN transactions t ON t.id = l.transaction_id
       WHERE l.transaction_id = ?`,
      lendingId,
    );
    if (!lending) throw new Error('That lending no longer exists.');
    if (entry.amountMinor > lending.owedMinor) {
      const owed = formatMoney({ currency: lending.currency, amountMinor: Math.max(0, lending.owedMinor) });
      throw new Error(`That’s more than the ${owed} still owed.`);
    }
    await db.runAsync(
      'INSERT INTO lending_repayments (lending_id, repaid_at, amount_minor) VALUES (?, ?, ?)',
      lendingId,
      maldivesIsoTimestamp(entry.repaidAt),
      entry.amountMinor,
    );
  });
}

export async function deleteRepayment(db: Database, repaymentId: number): Promise<void> {
  await writeTransaction(db, async () => {
    await db.runAsync('DELETE FROM lending_repayments WHERE id = ?', repaymentId);
  });
}

export async function listRepayments(db: Database, lendingId: number): Promise<Repayment[]> {
  return db.getAllAsync<Repayment>(
    `SELECT id, repaid_at AS repaidAt, amount_minor AS amountMinor
     FROM lending_repayments WHERE lending_id = ? ORDER BY repaid_at, id`,
    lendingId,
  );
}
