import type { CardTransaction } from '@/sms/card-transaction';
import { parseCardTransactionSms } from '@/sms/parse-card-transaction-sms';

import { writeTransaction, type Database } from './database';

export type StoredTransaction = CardTransaction & { id: number };
export type UnrecognizedSms = { id: number; body: string; receivedAt: string };
export type TransactionsOverview = {
  transactions: StoredTransaction[];
  unrecognizedCount: number;
};

type SmsParser = (body: string) => CardTransaction | null;

const UNRECOGNIZED_SMS = `
  FROM sms_messages s
  LEFT JOIN transactions t ON t.sms_id = s.id
  WHERE t.id IS NULL`;

export async function ingestSms(
  db: Database,
  body: string,
  receivedAt: Date,
  parse: SmsParser = parseCardTransactionSms,
): Promise<void> {
  const text = body.trim();
  await writeTransaction(db, async () => {
    const inserted = await db.runAsync(
      'INSERT INTO sms_messages (body, received_at) VALUES (?, ?) ON CONFLICT (body) DO NOTHING',
      text,
      receivedAt.toISOString(),
    );
    if (inserted.changes === 0) return;

    const transaction = parse(text);
    if (transaction) await insertTransaction(db, inserted.lastInsertRowId, transaction);
  });
}

export async function reparseUnrecognizedSms(
  db: Database,
  parse: SmsParser = parseCardTransactionSms,
): Promise<void> {
  await writeTransaction(db, async () => {
    const unrecognized = await db.getAllAsync<{ id: number; body: string }>(
      `SELECT s.id, s.body ${UNRECOGNIZED_SMS}`,
    );
    for (const sms of unrecognized) {
      const transaction = parse(sms.body);
      if (transaction) await insertTransaction(db, sms.id, transaction);
    }
  });
}

export async function deleteUnrecognizedSms(db: Database, smsId: number): Promise<void> {
  await writeTransaction(db, async () => {
    await db.runAsync(
      'DELETE FROM sms_messages WHERE id = ? AND NOT EXISTS (SELECT 1 FROM transactions WHERE sms_id = ?)',
      smsId,
      smsId,
    );
  });
}

export async function loadTransactionsOverview(db: Database): Promise<TransactionsOverview> {
  const [transactions, unrecognized] = await Promise.all([
    listTransactions(db),
    db.getFirstAsync<{ count: number }>(`SELECT COUNT(*) AS count ${UNRECOGNIZED_SMS}`),
  ]);
  return { transactions, unrecognizedCount: unrecognized?.count ?? 0 };
}

export async function listUnrecognizedSms(db: Database): Promise<UnrecognizedSms[]> {
  return db.getAllAsync<UnrecognizedSms>(
    `SELECT s.id, s.body, s.received_at AS receivedAt ${UNRECOGNIZED_SMS} ORDER BY s.received_at DESC, s.id DESC`,
  );
}

export async function listTransactions(db: Database): Promise<StoredTransaction[]> {
  const rows = await db.getAllAsync<TransactionRow>(
    `SELECT id, bank, card_last4, occurred_at, currency, amount_minor, merchant,
            merchant_country, reference_no, approval_code
     FROM transactions
     ORDER BY occurred_at DESC, id DESC`,
  );
  return rows.map(toStoredTransaction);
}

async function insertTransaction(db: Database, smsId: number, t: CardTransaction): Promise<void> {
  await db.runAsync(
    `INSERT INTO transactions (
       sms_id, bank, card_last4, occurred_at, currency, amount_minor, merchant,
       merchant_country, reference_no, approval_code
     ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
    smsId,
    t.bank,
    t.cardLast4,
    t.occurredAt,
    t.currency,
    t.amountMinor,
    t.merchant,
    t.merchantCountry ?? null,
    t.referenceNo ?? null,
    t.approvalCode,
  );
}

type TransactionRow = {
  id: number;
  bank: CardTransaction['bank'];
  card_last4: string;
  occurred_at: string;
  currency: string;
  amount_minor: number;
  merchant: string;
  merchant_country: string | null;
  reference_no: string | null;
  approval_code: string;
};

function toStoredTransaction(row: TransactionRow): StoredTransaction {
  return {
    id: row.id,
    bank: row.bank,
    cardLast4: row.card_last4,
    occurredAt: row.occurred_at,
    currency: row.currency,
    amountMinor: row.amount_minor,
    merchant: row.merchant,
    merchantCountry: row.merchant_country ?? undefined,
    referenceNo: row.reference_no ?? undefined,
    approvalCode: row.approval_code,
  };
}
