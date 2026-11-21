import type { CardTransaction } from '@/sms/card-transaction';
import { parseCardTransactionSms } from '@/sms/parse-card-transaction-sms';

import type { Database } from './database';

export type StoredTransaction = CardTransaction & { id: number };

export async function ingestSms(db: Database, body: string, receivedAt: Date): Promise<void> {
  const text = body.trim();
  await db.withTransactionAsync(async () => {
    const inserted = await db.runAsync(
      'INSERT INTO sms_messages (body, received_at) VALUES (?, ?) ON CONFLICT (body) DO NOTHING',
      text,
      receivedAt.toISOString(),
    );
    if (inserted.changes === 0) return;

    const transaction = parseCardTransactionSms(text);
    if (transaction) await insertTransaction(db, inserted.lastInsertRowId, transaction);
  });
}

export async function reparseUnrecognizedSms(db: Database): Promise<void> {
  const unrecognized = await db.getAllAsync<{ id: number; body: string }>(
    `SELECT s.id, s.body FROM sms_messages s
     LEFT JOIN transactions t ON t.sms_id = s.id
     WHERE t.id IS NULL`,
  );

  await db.withTransactionAsync(async () => {
    for (const sms of unrecognized) {
      const transaction = parseCardTransactionSms(sms.body);
      if (transaction) await insertTransaction(db, sms.id, transaction);
    }
  });
}

export async function listTransactions(db: Database): Promise<StoredTransaction[]> {
  const rows = await db.getAllAsync<TransactionRow>(
    `SELECT id, bank, card_last4, occurred_at, currency, amount_minor, merchant,
            merchant_country, transaction_type, status, reference_no, approval_code
     FROM transactions
     ORDER BY occurred_at DESC`,
  );
  return rows.map(toStoredTransaction);
}

export async function countUnrecognizedSms(db: Database): Promise<number> {
  const row = await db.getFirstAsync<{ count: number }>(
    `SELECT COUNT(*) AS count FROM sms_messages s
     LEFT JOIN transactions t ON t.sms_id = s.id
     WHERE t.id IS NULL`,
  );
  return row?.count ?? 0;
}

async function insertTransaction(db: Database, smsId: number, t: CardTransaction): Promise<void> {
  await db.runAsync(
    `INSERT INTO transactions (
       sms_id, bank, card_last4, occurred_at, currency, amount_minor, merchant,
       merchant_country, transaction_type, status, reference_no, approval_code
     ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
    smsId,
    t.bank,
    t.cardLast4,
    t.occurredAt,
    t.currency,
    t.amountMinor,
    t.merchant,
    t.merchantCountry ?? null,
    t.transactionType ?? null,
    t.status,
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
  transaction_type: string | null;
  status: string;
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
    transactionType: row.transaction_type ?? undefined,
    status: row.status,
    referenceNo: row.reference_no ?? undefined,
    approvalCode: row.approval_code,
  };
}
