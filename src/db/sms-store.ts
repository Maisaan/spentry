import type { Bank, CardTransaction } from '@/sms/card-transaction';
import { parseCardTransactionSms } from '@/sms/parse-card-transaction-sms';
import { possibleTransferBank } from '@/sms/possible-transfer';
import { maldivesIsoTimestamp, shiftMonth, type Month } from '@/transactions/calendar';
import type { TransferDetails } from '@/transactions/transfer-reply';

import { writeTransaction, type Database, type SqlParam } from './database';

export type StoredCardTransaction = CardTransaction & { id: number; kind: 'card' };
/** `merchant` holds whoever received the transfer. */
export type StoredTransfer = Pick<CardTransaction, 'bank' | 'occurredAt' | 'currency' | 'amountMinor' | 'merchant'> & {
  id: number;
  kind: 'transfer';
};
export type StoredTransaction = StoredCardTransaction | StoredTransfer;
export type TransactionDetail = StoredTransaction & { smsBody: string };
export type UnrecognizedSms = { id: number; body: string; receivedAt: string; possibleTransferBank: Bank | null };
export type TransactionFilter = { month?: Month; bank?: Bank; search?: string };
export type TransactionsOverview = {
  transactions: StoredTransaction[];
  banks: Bank[];
  hasAnyTransactions: boolean;
  hasEarlierTransactions: boolean;
  possibleTransferCount: number;
  unreadableSmsCount: number;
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

export async function logTransfer(db: Database, smsId: number, transfer: TransferDetails): Promise<void> {
  await writeTransaction(db, async () => {
    const sms = await db.getFirstAsync<{ body: string; receivedAt: string }>(
      'SELECT body, received_at AS receivedAt FROM sms_messages WHERE id = ?',
      smsId,
    );
    const bank = sms && possibleTransferBank(sms.body);
    if (!sms || !bank) throw new Error('That SMS is no longer waiting to be logged as a transfer.');

    await db.runAsync(
      `INSERT INTO transactions (sms_id, kind, bank, occurred_at, currency, amount_minor, merchant)
       VALUES (?, 'transfer', ?, ?, ?, ?, ?)
       ON CONFLICT (sms_id) DO NOTHING`,
      smsId,
      bank,
      maldivesIsoTimestamp(new Date(sms.receivedAt)),
      transfer.currency,
      transfer.amountMinor,
      transfer.recipient,
    );
  });
}

export type TransactionEdit = Pick<StoredTransaction, 'merchant' | 'currency' | 'amountMinor'>;

/** The original SMS is kept untouched, so the bank's version stays visible next to the edit. */
export async function editTransaction(db: Database, transactionId: number, edit: TransactionEdit): Promise<void> {
  await writeTransaction(db, async () => {
    await db.runAsync(
      'UPDATE transactions SET merchant = ?, currency = ?, amount_minor = ? WHERE id = ?',
      edit.merchant,
      edit.currency,
      edit.amountMinor,
      transactionId,
    );
  });
}

export async function findSmsIdByBody(db: Database, body: string): Promise<number | null> {
  const row = await db.getFirstAsync<{ id: number }>('SELECT id FROM sms_messages WHERE body = ?', body.trim());
  return row?.id ?? null;
}

export async function deleteTransaction(db: Database, transactionId: number): Promise<void> {
  await writeTransaction(db, async () => {
    const row = await db.getFirstAsync<{ smsId: number }>(
      'SELECT sms_id AS smsId FROM transactions WHERE id = ?',
      transactionId,
    );
    if (!row) return;
    // The SMS goes too, or the next launch's reparse would recreate the transaction from it.
    await db.runAsync('DELETE FROM transactions WHERE id = ?', transactionId);
    await db.runAsync('DELETE FROM sms_messages WHERE id = ?', row.smsId);
  });
}

export async function loadTransactionsOverview(
  db: Database,
  filter: TransactionFilter = {},
): Promise<TransactionsOverview> {
  const [transactions, banks, flags, unrecognized] = await Promise.all([
    listTransactions(db, filter),
    db.getAllAsync<{ bank: Bank }>('SELECT DISTINCT bank FROM transactions ORDER BY bank'),
    db.getFirstAsync<{ hasAny: number; hasEarlier: number }>(
      `SELECT EXISTS (SELECT 1 FROM transactions) AS hasAny,
              EXISTS (SELECT 1 FROM transactions WHERE occurred_at < ?) AS hasEarlier`,
      filter.month ?? '',
    ),
    listUnrecognizedSms(db),
  ]);
  const possibleTransferCount = unrecognized.filter((sms) => sms.possibleTransferBank).length;
  return {
    transactions,
    banks: banks.map((row) => row.bank),
    hasAnyTransactions: Boolean(flags?.hasAny),
    hasEarlierTransactions: Boolean(flags?.hasEarlier),
    possibleTransferCount,
    unreadableSmsCount: unrecognized.length - possibleTransferCount,
  };
}

export async function getTransactionDetail(db: Database, transactionId: number): Promise<TransactionDetail | null> {
  const row = await db.getFirstAsync<TransactionRow & { sms_body: string }>(
    `SELECT ${TRANSACTION_COLUMNS}, s.body AS sms_body
     FROM transactions t JOIN sms_messages s ON s.id = t.sms_id
     WHERE t.id = ?`,
    transactionId,
  );
  return row && { ...toStoredTransaction(row), smsBody: row.sms_body };
}

export async function listUnrecognizedSms(db: Database): Promise<UnrecognizedSms[]> {
  const rows = await db.getAllAsync<Omit<UnrecognizedSms, 'possibleTransferBank'>>(
    `SELECT s.id, s.body, s.received_at AS receivedAt ${UNRECOGNIZED_SMS} ORDER BY s.received_at DESC, s.id DESC`,
  );
  return rows.map((sms) => ({ ...sms, possibleTransferBank: possibleTransferBank(sms.body) }));
}

const TRANSACTION_COLUMNS = `t.id, t.kind, t.bank, t.card_last4, t.occurred_at, t.currency, t.amount_minor, t.merchant,
  t.merchant_country, t.reference_no, t.approval_code`;

export async function listTransactions(
  db: Database,
  { month, bank, search }: TransactionFilter = {},
): Promise<StoredTransaction[]> {
  const conditions: string[] = [];
  const params: SqlParam[] = [];
  if (month) {
    // occurred_at is ISO text in one fixed offset, so month bounds compare as strings and use the index.
    conditions.push('t.occurred_at >= ? AND t.occurred_at < ?');
    params.push(month, shiftMonth(month, 1));
  }
  if (bank) {
    conditions.push('t.bank = ?');
    params.push(bank);
  }
  const searchText = search?.trim();
  if (searchText) {
    conditions.push("t.merchant LIKE ? ESCAPE '\\'");
    params.push(`%${searchText.replace(/[\\%_]/g, '\\$&')}%`);
  }

  const rows = await db.getAllAsync<TransactionRow>(
    `SELECT ${TRANSACTION_COLUMNS}
     FROM transactions t
     ${conditions.length > 0 ? `WHERE ${conditions.join(' AND ')}` : ''}
     ORDER BY t.occurred_at DESC, t.id DESC`,
    ...params,
  );
  return rows.map(toStoredTransaction);
}

async function insertTransaction(db: Database, smsId: number, t: CardTransaction): Promise<void> {
  await db.runAsync(
    `INSERT INTO transactions (
       sms_id, kind, bank, card_last4, occurred_at, currency, amount_minor, merchant,
       merchant_country, reference_no, approval_code
     ) VALUES (?, 'card', ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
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
  kind: StoredTransaction['kind'];
  bank: Bank;
  card_last4: string | null;
  occurred_at: string;
  currency: string;
  amount_minor: number;
  merchant: string;
  merchant_country: string | null;
  reference_no: string | null;
  approval_code: string | null;
};

function toStoredTransaction(row: TransactionRow): StoredTransaction {
  const shared = {
    id: row.id,
    bank: row.bank,
    occurredAt: row.occurred_at,
    currency: row.currency,
    amountMinor: row.amount_minor,
    merchant: row.merchant,
  };
  if (row.kind === 'transfer') return { ...shared, kind: 'transfer' };
  if (row.card_last4 === null || row.approval_code === null) {
    throw new Error(`Card transaction ${row.id} is missing its card number or approval code.`);
  }
  return {
    ...shared,
    kind: 'card',
    cardLast4: row.card_last4,
    merchantCountry: row.merchant_country ?? undefined,
    referenceNo: row.reference_no ?? undefined,
    approvalCode: row.approval_code,
  };
}
