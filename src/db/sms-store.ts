import type { Bank, CardTransaction, SmsTransfer } from '@/sms/card-transaction';
import { isIgnoredSms } from '@/sms/ignored-sms';
import { parseTransferSms } from '@/sms/parse-transfer-sms';
import { parseCardTransactionSms } from '@/sms/parse-card-transaction-sms';
import { parseCardPasswordSms, type CardPassword } from '@/sms/card-password';
import { passwordValidity, type PasswordValidity } from '@/sms/password-validity';
import { possibleTransferBank, SCAN_TO_PAY_WINDOW_MS } from '@/sms/possible-transfer';
import type { TransferSlip } from '@/slips/parse-transfer-slip';
import { maldivesIsoTimestamp, shiftMonth, type Month } from '@/transactions/calendar';
import { guessCategory, isCategoryId, type CategoryId } from '@/transactions/categories';
import type { CurrencyTotal } from '@/transactions/money';
import type { TransferDetails } from '@/transactions/transfer-reply';

import { writeTransaction, type Database, type SqlParam } from './database';

/** Money lent out of a transaction, and how much of it has come back so far. */
export type Lending = { repaidMinor: number; owedMinor: number; lastRepaidAt: string | null };
type SharedFields = Pick<CardTransaction, 'occurredAt' | 'currency' | 'amountMinor' | 'merchant'> & {
  id: number;
  category: CategoryId;
  lending: Lending | null;
  /** A transfer between your own accounts, which isn't spending. */
  isSelfTransfer: boolean;
  hasSms: boolean;
  /** Null until a household decides it; new transactions in an active household start visible. */
  householdVisibility: 'visible' | 'hidden' | null;
  /** The household entry this transaction is shown as, if any. */
  householdRecordName: string | null;
};
/** `merchant` is the name to show (yours, if you renamed it); `merchantInSms` is how the bank wrote it. */
export type StoredCardTransaction = Omit<CardTransaction, 'cardLast4' | 'approvalCode'> &
  Partial<Pick<CardTransaction, 'cardLast4' | 'approvalCode'>> &
  SharedFields & { kind: 'card'; merchantInSms: string };
/** `merchant` holds whoever received the transfer, or "<bank> transfer" until you name them. */
export type StoredTransfer = SharedFields & { kind: 'transfer'; bank: Bank; isNamed: boolean };
type StoredCashTransaction = SharedFields & { kind: 'cash' };
export type StoredTransaction = StoredCardTransaction | StoredTransfer | StoredCashTransaction;
/** Where the money came from: a bank account or cash. */
export type Source = Bank | 'Cash';
export type TransactionDetail = StoredTransaction & { smsBody: string | null; slipText: string | null };
export type UnrecognizedSms = {
  id: number;
  body: string;
  receivedAt: string;
  possibleTransferBank: Bank | null;
  /** A card payment password whose purchase SMS hasn't arrived. */
  cardPassword: CardPassword | null;
};
/** A possible transfer may really be a scan to pay whose purchase SMS came in too late to drop it. */
export type SmsToReview = UnrecognizedSms & {
  passwordIssuedAt: string | null;
  nearbyCardPurchase: StoredCardTransaction | null;
};
export type PastedSmsOutcome = 'logged' | 'already-logged' | 'unrecognized';
type TransactionFilter = { month?: Month; source?: Source; search?: string; onlyLending?: boolean };
export type TransactionsOverview = {
  transactions: StoredTransaction[];
  sources: Source[];
  hasAnyTransactions: boolean;
  hasEarlierTransactions: boolean;
  possibleTransferCount: number;
  missedPurchaseCount: number;
  unreadableSmsCount: number;
  owedLending: OwedLending;
};
export type OwedLending = { count: number; owedTotals: CurrencyTotal[] };

type SmsParser = (body: string) => CardTransaction | null;

export function sourceOf(transaction: StoredTransaction): Source {
  return transaction.kind === 'cash' ? 'Cash' : transaction.bank;
}

const UNRECOGNIZED_SMS = `
  FROM sms_messages s
  LEFT JOIN transactions t ON t.sms_id = s.id
  WHERE t.id IS NULL`;

export function ingestSms(
  db: Database,
  body: string,
  receivedAt: Date,
  parse: SmsParser = parseCardTransactionSms,
): Promise<{ isNew: boolean }> {
  return storeSms(db, { body, receivedAt, wasPasted: false }, parse);
}

export async function logPastedSms(
  db: Database,
  body: string,
  pastedAt: Date,
  parse: SmsParser = parseCardTransactionSms,
): Promise<PastedSmsOutcome> {
  const text = body.trim();
  if (!parse(text) && !parseTransferSms(text)) return 'unrecognized';
  const { isNew } = await storeSms(db, { body, receivedAt: pastedAt, wasPasted: true }, parse);
  return isNew ? 'logged' : 'already-logged';
}

async function storeSms(
  db: Database,
  sms: { body: string; receivedAt: Date; wasPasted: boolean },
  parse: SmsParser,
): Promise<{ isNew: boolean }> {
  const text = sms.body.trim();
  if (isIgnoredSms(text)) return { isNew: false };
  let isNew = false;
  await writeTransaction(db, async () => {
    const inserted = await db.runAsync(
      'INSERT INTO sms_messages (body, received_at, was_pasted) VALUES (?, ?, ?) ON CONFLICT (body) DO NOTHING',
      text,
      sms.receivedAt.toISOString(),
      sms.wasPasted ? 1 : 0,
    );
    isNew = inserted.changes > 0;
    if (!isNew) return;

    const transaction = parse(text);
    if (transaction) {
      await recordCardPurchase(db, inserted.lastInsertRowId, transaction);
      await deleteScanToPayPasswords(db, transaction.bank, sms.receivedAt);
    } else {
      const transfer = parseTransferSms(text);
      if (transfer) await recordSmsTransfer(db, inserted.lastInsertRowId, transfer);
    }
    await deleteCardPasswordsWithPurchase(db);
  });
  return { isNew };
}

async function deleteScanToPayPasswords(db: Database, bank: Bank, purchaseReceivedAt: Date): Promise<void> {
  const recentUnrecognized = await db.getAllAsync<{ id: number; body: string }>(
    `SELECT s.id, s.body ${UNRECOGNIZED_SMS} AND s.received_at BETWEEN ? AND ?`,
    new Date(purchaseReceivedAt.getTime() - SCAN_TO_PAY_WINDOW_MS).toISOString(),
    purchaseReceivedAt.toISOString(),
  );
  for (const sms of recentUnrecognized) {
    if (possibleTransferBank(sms.body) === bank) await db.runAsync('DELETE FROM sms_messages WHERE id = ?', sms.id);
  }
}

async function deleteCardPasswordsWithPurchase(db: Database): Promise<void> {
  for (const sms of await listUnrecognizedSms(db)) {
    if (!sms.cardPassword) continue;
    const validity = passwordValidity(sms.body, new Date(sms.receivedAt));
    if (await hasPurchaseForCardPassword(db, sms.cardPassword, validity)) {
      await db.runAsync('DELETE FROM sms_messages WHERE id = ?', sms.id);
    }
  }
}

// MIB states purchase times to the minute, so a purchase can read up to 59 seconds before the password.
const PURCHASE_TIME_ROUNDING_MS = 60_000;

async function hasPurchaseForCardPassword(
  db: Database,
  { currency, amountMinor }: CardPassword,
  { issuedAt, expiresAt }: PasswordValidity,
): Promise<boolean> {
  const row = await db.getFirstAsync<{ found: number }>(
    `SELECT EXISTS (
       SELECT 1 FROM transactions
       WHERE kind = 'card' AND currency = ? AND amount_minor = ?
         AND julianday(occurred_at) BETWEEN julianday(?) AND julianday(?)
     ) AS found`,
    currency,
    amountMinor,
    new Date(issuedAt.getTime() - PURCHASE_TIME_ROUNDING_MS).toISOString(),
    expiresAt.toISOString(),
  );
  return Boolean(row?.found);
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
      const transfer = transaction ? null : parseTransferSms(sms.body);
      if (transaction) await recordCardPurchase(db, sms.id, transaction);
      else if (transfer) await recordSmsTransfer(db, sms.id, transfer);
    }
    await deleteCardPasswordsWithPurchase(db);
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
      maldivesIsoTimestamp(passwordValidity(sms.body, new Date(sms.receivedAt)).issuedAt),
      transfer.currency,
      transfer.amountMinor,
      transfer.recipient,
    );
  });
}

// The payment password doesn't name its bank; only BML has been seen sending it.
const CARD_PASSWORD_BANK: Bank = 'BML';

export async function logMissedPurchase(db: Database, smsId: number): Promise<void> {
  await writeTransaction(db, async () => {
    const sms = await db.getFirstAsync<{ body: string; receivedAt: string }>(
      'SELECT body, received_at AS receivedAt FROM sms_messages WHERE id = ?',
      smsId,
    );
    const password = sms && parseCardPasswordSms(sms.body);
    if (!sms || !password) throw new Error('That SMS is no longer waiting to be logged as a purchase.');

    await db.runAsync(
      `INSERT INTO transactions (sms_id, kind, bank, occurred_at, currency, amount_minor, merchant)
       VALUES (?, 'card', ?, ?, ?, ?, ?)
       ON CONFLICT (sms_id) DO NOTHING`,
      smsId,
      CARD_PASSWORD_BANK,
      maldivesIsoTimestamp(passwordValidity(sms.body, new Date(sms.receivedAt)).issuedAt),
      password.currency,
      password.amountMinor,
      password.merchant,
    );
  });
}

export async function addCashTransaction(
  db: Database,
  entry: Pick<StoredCashTransaction, 'merchant' | 'currency' | 'amountMinor' | 'category'> & { occurredAt: Date },
): Promise<void> {
  await writeTransaction(db, async () => {
    await db.runAsync(
      `INSERT INTO transactions (kind, occurred_at, currency, amount_minor, merchant, category)
       VALUES ('cash', ?, ?, ?, ?, ?)`,
      maldivesIsoTimestamp(entry.occurredAt),
      entry.currency,
      entry.amountMinor,
      entry.merchant,
      entry.category,
    );
  });
}

// Fresh slips state times to the minute, and a transfer logged from its password SMS is timed when the password was issued.
const SAME_TRANSFER_WINDOW_MS = 3 * 60_000;
const SLIP_TIME_ROUNDING_MS = 60_000;

type TransferToMatch = Pick<TransferSlip, 'bank' | 'occurredAt' | 'currency' | 'amountMinor' | 'references'>;

const SAME_TRANSFER = `t.kind = 'transfer' AND t.bank = ?
  AND (
    t.reference_no IN (SELECT value FROM json_each(?))
    OR (t.currency = ? AND t.amount_minor = ? AND abs(julianday(t.occurred_at) - julianday(?)) * 86400000 <= ?)
  )`;
const NEAREST_FIRST = 'ORDER BY abs(julianday(t.occurred_at) - julianday(?)) LIMIT 1';

function sameTransferParams(transfer: TransferToMatch): SqlParam[] {
  const { bank, references, currency, amountMinor, occurredAt } = transfer;
  return [bank, JSON.stringify(references), currency, amountMinor, occurredAt, SAME_TRANSFER_WINDOW_MS, occurredAt];
}

/** A named transfer already logged that is probably the one on this slip: same id, or same amount at about the same time. */
export async function findTransferLikeSlip(db: Database, slip: TransferToMatch): Promise<StoredTransfer | null> {
  const row = await db.getFirstAsync<TransactionRow>(
    `SELECT ${TRANSACTION_COLUMNS} FROM ${TRANSACTIONS_WITH_NAMES}
     WHERE ${SAME_TRANSFER} AND t.merchant <> '' ${NEAREST_FIRST}`,
    ...sameTransferParams(slip),
  );
  const transaction = row && toStoredTransaction(row);
  return transaction?.kind === 'transfer' ? transaction : null;
}

/**
 * Names the matching transfer the bank already texted, if any. Otherwise logs a new one,
 * taking over its waiting password SMS, if there is one, so it leaves the review list.
 * Matching goes by the slip's own time and ids, which the review sheet can't change.
 * A null `category` keeps the one the texted transfer already has.
 */
export async function logSlipTransfer(
  db: Database,
  entry: Pick<StoredTransfer, 'bank' | 'merchant' | 'currency' | 'amountMinor' | 'isSelfTransfer'> & {
    category: CategoryId | null;
    occurredAt: Date;
    slipText: string;
    slip: Pick<TransferSlip, 'occurredAt' | 'references'>;
  },
): Promise<void> {
  const { occurredAt: slipOccurredAt, references } = entry.slip;
  await writeTransaction(db, async () => {
    const texted = await db.getFirstAsync<{ id: number }>(
      `SELECT t.id FROM transactions t WHERE ${SAME_TRANSFER} AND t.merchant = '' ${NEAREST_FIRST}`,
      ...sameTransferParams({ ...entry, occurredAt: slipOccurredAt, references }),
    );
    if (texted) {
      // A lending you marked outranks the slip's guess that the money went to your own account.
      await db.runAsync(
        `UPDATE transactions
         SET merchant = ?, category = COALESCE(?, category), slip_text = ?,
             is_self_transfer = (? AND NOT EXISTS (SELECT 1 FROM lendings WHERE transaction_id = transactions.id))
         WHERE id = ?`,
        entry.merchant,
        entry.category,
        entry.slipText,
        entry.isSelfTransfer ? 1 : 0,
        texted.id,
      );
      return;
    }

    await db.runAsync(
      `INSERT INTO transactions (
         sms_id, kind, bank, occurred_at, currency, amount_minor, merchant, reference_no, category, slip_text,
         is_self_transfer
       ) VALUES (?, 'transfer', ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
      await findPasswordSmsForTransfer(db, entry.bank, new Date(slipOccurredAt)),
      entry.bank,
      maldivesIsoTimestamp(entry.occurredAt),
      entry.currency,
      entry.amountMinor,
      entry.merchant,
      references[0] ?? null,
      entry.category,
      entry.slipText,
      entry.isSelfTransfer ? 1 : 0,
    );
  });
}

/** Only a transfer can be a self transfer, and then it can't be a lending. */
export async function setSelfTransfer(db: Database, transactionId: number, isSelfTransfer: boolean): Promise<void> {
  await writeTransaction(db, async () => {
    const row = await findTransactionKind(db, transactionId);
    if (row.kind !== 'transfer') throw new Error('Only transfers can be self transfers.');
    if (isSelfTransfer) await db.runAsync('DELETE FROM lendings WHERE transaction_id = ?', transactionId);
    await db.runAsync('UPDATE transactions SET is_self_transfer = ? WHERE id = ?', isSelfTransfer ? 1 : 0, transactionId);
  });
}

// A slip pasted before its SMS arrived already holds the transfer, so the SMS joins it.
async function recordSmsTransfer(db: Database, smsId: number, transfer: SmsTransfer): Promise<void> {
  const references = transfer.referenceNo ? [transfer.referenceNo] : [];
  const fromSlip = await db.getFirstAsync<{ id: number }>(
    `SELECT t.id FROM transactions t WHERE ${SAME_TRANSFER} AND t.sms_id IS NULL AND t.slip_text IS NOT NULL ${NEAREST_FIRST}`,
    ...sameTransferParams({ ...transfer, references }),
  );
  if (fromSlip) {
    await db.runAsync(
      'UPDATE transactions SET sms_id = ?, occurred_at = ? WHERE id = ?',
      smsId,
      transfer.occurredAt,
      fromSlip.id,
    );
    return;
  }
  await db.runAsync(
    `INSERT INTO transactions (sms_id, kind, bank, occurred_at, currency, amount_minor, merchant, reference_no)
     VALUES (?, 'transfer', ?, ?, ?, ?, '', ?)`,
    smsId,
    transfer.bank,
    transfer.occurredAt,
    transfer.currency,
    transfer.amountMinor,
    transfer.referenceNo ?? null,
  );
}

async function findPasswordSmsForTransfer(db: Database, bank: Bank, occurredAt: Date): Promise<number | null> {
  const time = occurredAt.getTime();
  const password = (await listUnrecognizedSms(db)).find((sms) => {
    if (sms.possibleTransferBank !== bank) return false;
    const { issuedAt, expiresAt } = passwordValidity(sms.body, new Date(sms.receivedAt));
    return time >= issuedAt.getTime() - SLIP_TIME_ROUNDING_MS && time <= expiresAt.getTime();
  });
  return password?.id ?? null;
}

export async function lastCashCategoryFor(db: Database, merchant: string): Promise<CategoryId | null> {
  const row = await db.getFirstAsync<{ category: string }>(
    `SELECT category FROM transactions
     WHERE kind = 'cash' AND merchant = ? COLLATE NOCASE AND category IS NOT NULL
     ORDER BY occurred_at DESC LIMIT 1`,
    merchant.trim(),
  );
  return row && isCategoryId(row.category) ? row.category : null;
}

export async function listUsedCurrencies(db: Database): Promise<string[]> {
  const rows = await db.getAllAsync<{ currency: string }>(
    'SELECT currency FROM transactions GROUP BY currency ORDER BY COUNT(*) DESC',
  );
  return rows.map((row) => row.currency);
}

/**
 * A card purchase's new name renames that merchant everywhere, including future SMS;
 * other names and any amount change apply to that one transaction.
 */
export async function editTransaction(
  db: Database,
  transactionId: number,
  edit: Pick<StoredTransaction, 'merchant' | 'currency' | 'amountMinor'>,
): Promise<void> {
  await writeTransaction(db, async () => {
    const row = await findTransactionKind(db, transactionId);
    await db.runAsync(
      'UPDATE transactions SET currency = ?, amount_minor = ? WHERE id = ?',
      edit.currency,
      edit.amountMinor,
      transactionId,
    );
    if (row.kind !== 'card') {
      await db.runAsync('UPDATE transactions SET merchant = ? WHERE id = ?', edit.merchant, transactionId);
      return;
    }
    await updateMerchantProfile(db, row.merchant, {
      display_name: edit.merchant === row.merchant ? null : edit.merchant,
    });
  });
}

/** Like a rename, a card purchase's category applies to every purchase from that merchant. */
export async function setTransactionCategory(db: Database, transactionId: number, category: CategoryId): Promise<void> {
  await writeTransaction(db, async () => {
    const row = await findTransactionKind(db, transactionId);
    if (row.kind === 'card') await updateMerchantProfile(db, row.merchant, { category });
    else await db.runAsync('UPDATE transactions SET category = ? WHERE id = ?', category, transactionId);
  });
}

async function findTransactionKind(
  db: Database,
  transactionId: number,
): Promise<{ kind: StoredTransaction['kind']; merchant: string }> {
  const row = await db.getFirstAsync<{ kind: StoredTransaction['kind']; merchant: string }>(
    'SELECT kind, merchant FROM transactions WHERE id = ?',
    transactionId,
  );
  if (!row) throw new Error('That transaction no longer exists.');
  return row;
}

async function updateMerchantProfile(
  db: Database,
  merchantInSms: string,
  change: { display_name: string | null } | { category: CategoryId },
): Promise<void> {
  const [column, value] = Object.entries(change)[0];
  await db.runAsync('INSERT INTO merchant_profiles (merchant_in_sms) VALUES (?) ON CONFLICT DO NOTHING', merchantInSms);
  await db.runAsync(`UPDATE merchant_profiles SET ${column} = ? WHERE merchant_in_sms = ?`, value, merchantInSms);
  await db.runAsync(
    'DELETE FROM merchant_profiles WHERE merchant_in_sms = ? AND display_name IS NULL AND category IS NULL',
    merchantInSms,
  );
}

export async function findSmsIdByBody(db: Database, body: string): Promise<number | null> {
  const row = await db.getFirstAsync<{ id: number }>('SELECT id FROM sms_messages WHERE body = ?', body.trim());
  return row?.id ?? null;
}

export async function deleteTransaction(db: Database, transactionId: number): Promise<void> {
  await writeTransaction(db, async () => {
    const row = await db.getFirstAsync<{ smsId: number | null }>(
      'SELECT sms_id AS smsId FROM transactions WHERE id = ?',
      transactionId,
    );
    if (!row) return;
    await db.runAsync('DELETE FROM transactions WHERE id = ?', transactionId);
    // The SMS goes too, or the next launch's reparse would recreate the transaction from it.
    if (row.smsId !== null) await db.runAsync('DELETE FROM sms_messages WHERE id = ?', row.smsId);
  });
}

export async function loadTransactionsOverview(
  db: Database,
  filter: TransactionFilter = {},
): Promise<TransactionsOverview> {
  const [transactions, sources, flags, unrecognized, owedByCurrency] = await Promise.all([
    listTransactions(db, filter),
    db.getAllAsync<{ source: Source }>(
      `SELECT DISTINCT ${SOURCE} AS source FROM transactions t ORDER BY t.bank IS NULL, source`,
    ),
    db.getFirstAsync<{ hasAny: number; hasEarlier: number }>(
      `SELECT EXISTS (SELECT 1 FROM transactions) AS hasAny,
              EXISTS (SELECT 1 FROM transactions WHERE occurred_at < ?) AS hasEarlier`,
      filter.month ?? '',
    ),
    listUnrecognizedSms(db),
    db.getAllAsync<CurrencyTotal & { count: number }>(
      `SELECT t.currency, COUNT(*) AS count, SUM(${OWED}) AS amountMinor
       FROM transactions t ${LENDING_JOINS} WHERE l.transaction_id IS NOT NULL AND ${OWED} > 0
       GROUP BY t.currency`,
    ),
  ]);
  const possibleTransferCount = unrecognized.filter((sms) => sms.possibleTransferBank).length;
  const missedPurchaseCount = unrecognized.filter((sms) => sms.cardPassword).length;
  return {
    transactions,
    sources: sources.map((row) => row.source),
    hasAnyTransactions: Boolean(flags?.hasAny),
    hasEarlierTransactions: Boolean(flags?.hasEarlier),
    possibleTransferCount,
    missedPurchaseCount,
    unreadableSmsCount: unrecognized.length - possibleTransferCount - missedPurchaseCount,
    owedLending: {
      count: owedByCurrency.reduce((sum, row) => sum + row.count, 0),
      owedTotals: owedByCurrency.map(({ currency, amountMinor }) => ({ currency, amountMinor })),
    },
  };
}

export async function getTransactionDetail(db: Database, transactionId: number): Promise<TransactionDetail | null> {
  const row = await db.getFirstAsync<TransactionRow & { sms_body: string | null; slip_text: string | null }>(
    `SELECT ${TRANSACTION_COLUMNS}, s.body AS sms_body, t.slip_text
     FROM ${TRANSACTIONS_WITH_NAMES} LEFT JOIN sms_messages s ON s.id = t.sms_id
     WHERE t.id = ?`,
    transactionId,
  );
  return row && { ...toStoredTransaction(row), smsBody: row.sms_body, slipText: row.slip_text };
}

export async function listUnrecognizedSms(db: Database): Promise<UnrecognizedSms[]> {
  const rows = await db.getAllAsync<Pick<UnrecognizedSms, 'id' | 'body' | 'receivedAt'>>(
    `SELECT s.id, s.body, s.received_at AS receivedAt ${UNRECOGNIZED_SMS} ORDER BY s.received_at DESC, s.id DESC`,
  );
  return rows.map((sms) => ({
    ...sms,
    possibleTransferBank: possibleTransferBank(sms.body),
    cardPassword: parseCardPasswordSms(sms.body),
  }));
}

export async function listSmsToReview(db: Database): Promise<SmsToReview[]> {
  const unrecognized = await listUnrecognizedSms(db);
  return Promise.all(
    unrecognized.map(async (sms) => {
      if (!sms.possibleTransferBank && !sms.cardPassword) {
        return { ...sms, passwordIssuedAt: null, nearbyCardPurchase: null };
      }
      const validity = passwordValidity(sms.body, new Date(sms.receivedAt));
      return {
        ...sms,
        passwordIssuedAt: validity.issuedAt.toISOString(),
        nearbyCardPurchase: sms.possibleTransferBank
          ? await findCardPurchaseWhileValid(db, sms.possibleTransferBank, validity)
          : null,
      };
    }),
  );
}

async function findCardPurchaseWhileValid(
  db: Database,
  bank: Bank,
  { issuedAt, expiresAt }: PasswordValidity,
): Promise<StoredCardTransaction | null> {
  const row = await db.getFirstAsync<TransactionRow>(
    `SELECT ${TRANSACTION_COLUMNS}
     FROM ${TRANSACTIONS_WITH_NAMES}
     WHERE t.kind = 'card' AND t.bank = ? AND julianday(t.occurred_at) BETWEEN julianday(?) AND julianday(?)
     ORDER BY julianday(t.occurred_at), t.id
     LIMIT 1`,
    bank,
    issuedAt.toISOString(),
    expiresAt.toISOString(),
  );
  const transaction = row && toStoredTransaction(row);
  return transaction?.kind === 'card' ? transaction : null;
}

const SOURCE = `COALESCE(t.bank, 'Cash')`;

const LENDING_JOINS = `LEFT JOIN lendings l ON l.transaction_id = t.id
  LEFT JOIN (
    SELECT lending_id, SUM(amount_minor) AS repaid_minor, MAX(repaid_at) AS last_repaid_at
    FROM lending_repayments GROUP BY lending_id
  ) r
    ON r.lending_id = t.id`;

const OWED = 't.amount_minor - COALESCE(r.repaid_minor, 0)';

const TRANSACTIONS_WITH_NAMES = `transactions t
  LEFT JOIN merchant_profiles p ON t.kind = 'card' AND p.merchant_in_sms = t.merchant
  ${LENDING_JOINS}`;

const TRANSACTION_COLUMNS = `t.id, t.kind, t.bank, t.card_last4, t.occurred_at, t.currency, t.amount_minor,
  COALESCE(p.display_name, t.merchant) AS merchant, t.merchant AS merchant_in_sms,
  t.merchant_country, t.reference_no, t.approval_code, COALESCE(t.category, p.category) AS category,
  t.is_self_transfer, t.sms_id IS NOT NULL AS has_sms, l.transaction_id IS NOT NULL AS is_lent, COALESCE(r.repaid_minor, 0) AS lending_repaid_minor,
  r.last_repaid_at AS lending_last_repaid_at, t.household_visibility, t.household_record_name`;

export async function listTransactions(
  db: Database,
  { month, source, search, onlyLending }: TransactionFilter = {},
): Promise<StoredTransaction[]> {
  const conditions: string[] = [];
  const params: SqlParam[] = [];
  if (month) {
    // occurred_at is ISO text in one fixed offset, so month bounds compare as strings and use the index.
    conditions.push('t.occurred_at >= ? AND t.occurred_at < ?');
    params.push(month, shiftMonth(month, 1));
  }
  if (source) {
    conditions.push(`${SOURCE} = ?`);
    params.push(source);
  }
  const searchText = search?.trim();
  if (searchText) {
    const pattern = `%${searchText.replace(/[\\%_]/g, '\\$&')}%`;
    conditions.push("(t.merchant LIKE ? ESCAPE '\\' OR p.display_name LIKE ? ESCAPE '\\')");
    params.push(pattern, pattern);
  }
  if (onlyLending) conditions.push('l.transaction_id IS NOT NULL');

  const rows = await db.getAllAsync<TransactionRow>(
    `SELECT ${TRANSACTION_COLUMNS}
     FROM ${TRANSACTIONS_WITH_NAMES}
     ${conditions.length > 0 ? `WHERE ${conditions.join(' AND ')}` : ''}
     ORDER BY t.occurred_at DESC, t.id DESC`,
    ...params,
  );
  return rows.map(toStoredTransaction);
}

export type HouseholdCandidate = StoredTransaction & { smsReceivedAt: string | null };

/** Every transaction not hidden from the household, plus any it already shows. */
export async function listHouseholdCandidates(db: Database): Promise<HouseholdCandidate[]> {
  const rows = await db.getAllAsync<TransactionRow & { sms_received_at: string | null }>(
    `SELECT ${TRANSACTION_COLUMNS}, s.received_at AS sms_received_at
     FROM ${TRANSACTIONS_WITH_NAMES} LEFT JOIN sms_messages s ON s.id = t.sms_id
     WHERE t.household_visibility IS NOT 'hidden' OR t.household_record_name IS NOT NULL
     ORDER BY t.occurred_at, t.id`,
  );
  return rows.map((row) => ({ ...toStoredTransaction(row), smsReceivedAt: row.sms_received_at }));
}

// A purchase you logged from its payment password is completed by its purchase SMS, however late that comes.
async function recordCardPurchase(db: Database, smsId: number, purchase: CardTransaction): Promise<void> {
  const loggedFromPassword = await findPurchaseLoggedFromPassword(db, purchase);
  if (!loggedFromPassword) return insertTransaction(db, smsId, purchase);

  await db.runAsync(
    `UPDATE transactions
     SET sms_id = ?, bank = ?, card_last4 = ?, occurred_at = ?, merchant = ?, merchant_country = ?,
         reference_no = ?, approval_code = ?
     WHERE id = ?`,
    smsId,
    purchase.bank,
    purchase.cardLast4,
    purchase.occurredAt,
    purchase.merchant,
    purchase.merchantCountry ?? null,
    purchase.referenceNo ?? null,
    purchase.approvalCode,
    loggedFromPassword.id,
  );
  // Only after the transaction points at the purchase SMS, or deleting the password SMS would cascade to it.
  await db.runAsync('DELETE FROM sms_messages WHERE id = ?', loggedFromPassword.passwordSmsId);
}

async function findPurchaseLoggedFromPassword(
  db: Database,
  purchase: CardTransaction,
): Promise<{ id: number; passwordSmsId: number } | null> {
  const candidates = await db.getAllAsync<{ id: number; passwordSmsId: number; body: string; receivedAt: string }>(
    `SELECT t.id, t.sms_id AS passwordSmsId, s.body, s.received_at AS receivedAt
     FROM transactions t JOIN sms_messages s ON s.id = t.sms_id
     WHERE t.kind = 'card' AND t.approval_code IS NULL AND t.currency = ? AND t.amount_minor = ?
     ORDER BY t.occurred_at, t.id`,
    purchase.currency,
    purchase.amountMinor,
  );
  const purchasedAt = new Date(purchase.occurredAt).getTime();
  return (
    candidates.find((candidate) => {
      if (!parseCardPasswordSms(candidate.body)) return false;
      const { issuedAt, expiresAt } = passwordValidity(candidate.body, new Date(candidate.receivedAt));
      return purchasedAt >= issuedAt.getTime() - PURCHASE_TIME_ROUNDING_MS && purchasedAt <= expiresAt.getTime();
    }) ?? null
  );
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
  bank: Bank | null;
  card_last4: string | null;
  occurred_at: string;
  currency: string;
  amount_minor: number;
  merchant: string;
  merchant_in_sms: string;
  merchant_country: string | null;
  reference_no: string | null;
  approval_code: string | null;
  category: string | null;
  is_self_transfer: number;
  has_sms: number;
  is_lent: number;
  lending_repaid_minor: number;
  lending_last_repaid_at: string | null;
  household_visibility: 'visible' | 'hidden' | null;
  household_record_name: string | null;
};

function toStoredTransaction(row: TransactionRow): StoredTransaction {
  const shared = {
    id: row.id,
    occurredAt: row.occurred_at,
    currency: row.currency,
    amountMinor: row.amount_minor,
    merchant: row.merchant,
    isSelfTransfer: Boolean(row.is_self_transfer),
    hasSms: Boolean(row.has_sms),
    householdVisibility: row.household_visibility,
    householdRecordName: row.household_record_name,
    lending: row.is_lent
      ? {
          repaidMinor: row.lending_repaid_minor,
          owedMinor: Math.max(0, row.amount_minor - row.lending_repaid_minor),
          lastRepaidAt: row.lending_last_repaid_at,
        }
      : null,
  };
  const chosenCategory = row.category !== null && isCategoryId(row.category) ? row.category : null;
  if (row.kind === 'cash') return { ...shared, kind: 'cash', category: chosenCategory ?? 'other' };
  if (row.bank === null) throw new Error(`Transaction ${row.id} is missing its bank.`);
  if (row.kind === 'transfer') {
    return {
      ...shared,
      kind: 'transfer',
      bank: row.bank,
      merchant: row.merchant || `${row.bank} transfer`,
      isNamed: row.merchant !== '',
      category: chosenCategory ?? 'transfers',
    };
  }
  return {
    ...shared,
    kind: 'card',
    bank: row.bank,
    category: chosenCategory ?? guessCategory(row.merchant_in_sms),
    merchantInSms: row.merchant_in_sms,
    cardLast4: row.card_last4 ?? undefined,
    merchantCountry: row.merchant_country ?? undefined,
    referenceNo: row.reference_no ?? undefined,
    approvalCode: row.approval_code ?? undefined,
  };
}
