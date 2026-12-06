/// <reference types="node" />

import { createHash } from 'node:crypto';
import { constants, copyFileSync, existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { basename, join } from 'node:path';
import { DatabaseSync } from 'node:sqlite';

import { it } from 'vitest';

import { outstandingBalances, shareAdjustments } from '@/household/balances';
import { monthBreakdown } from '@/household/month-breakdown';
import { describeRatio } from '@/household/ratio-text';
import { parseCardPasswordSms } from '@/sms/card-password';
import { isIgnoredSms } from '@/sms/ignored-sms';
import { parseCardTransactionSms } from '@/sms/parse-card-transaction-sms';
import { parseTransferSms } from '@/sms/parse-transfer-sms';
import { passwordValidity } from '@/sms/password-validity';
import { possibleTransferBank } from '@/sms/possible-transfer';
import { dayTitle, fullDateTime, maldivesToday, monthOf, monthTitle, type Month } from '@/transactions/calendar';
import { groupByDay } from '@/transactions/day-sections';
import { formatAmount, formatMoney, homeCurrencyTotal, summarizeInHomeCurrency, type ConversionRates } from '@/transactions/money';
import { homeCurrencyTotalsByGroup, spendingOf } from '@/transactions/spending';

import { listSmsPurchasesSince } from './capture-store';
import type { Database, SqlParam } from './database';
import {
  collectOutgoing,
  getHousehold,
  listHouseholdEntries,
  transactionHouseholdState,
  type HouseholdEntry,
} from './household-store';
import { listRepayments } from './lending-store';
import {
  getTransactionDetail,
  lastCashCategoryFor,
  listHouseholdCandidates,
  listSmsToReview,
  listTransactions,
  listUnrecognizedSms,
  listUsedCurrencies,
  loadTransactionsOverview,
  type Source,
} from './sms-store';

// The TS half of `spentry-verify dump` (apple/SpentryCore/Sources/spentry-verify/Dump.swift): same names, shapes and
// printing, so `diff` of the two outputs is the check. Run with vitest.verify.config.mts; never part of `pnpm test`.

const SEARCH_TERMS = ['a', 'mart', 'cafe', 'transfer', '%', '_', ' stelco ', 'no-such-merchant'];
const SOURCES: (Source | undefined)[] = [undefined, 'BML', 'MIB', 'Cash'];
const RATE_SETTINGS: [name: string, rates: ConversionRates][] = [
  ['none', new Map()],
  ['usd15.42', new Map([['USD', 15.42]])],
];

const SIDECAR_SUFFIXES = ['-wal', '-shm', '-journal'];

function fileDigests(path: string): Record<string, string> {
  const digests: Record<string, string> = {};
  for (const suffix of ['', ...SIDECAR_SUFFIXES]) {
    if (!existsSync(path + suffix)) continue;
    digests[basename(path + suffix)] = createHash('sha256').update(readFileSync(path + suffix)).digest('hex');
  }
  return digests;
}

/** Clones the file with its WAL sidecars, so the input itself is never opened. */
function openCopy(input: string, workDir: string): { db: Database; close: () => void } {
  const folder = mkdtempSync(join(workDir, 'spentry-dump-'));
  const copy = join(folder, basename(input));
  for (const suffix of ['', ...SIDECAR_SUFFIXES]) {
    if (existsSync(input + suffix)) copyFileSync(input + suffix, copy + suffix, constants.COPYFILE_FICLONE);
  }
  const sqlite = new DatabaseSync(copy);
  const db: Database = {
    async execAsync(source) {
      sqlite.exec(source);
    },
    async runAsync(source, ...params: SqlParam[]) {
      const result = sqlite.prepare(source).run(...params);
      return { changes: Number(result.changes), lastInsertRowId: Number(result.lastInsertRowid) };
    },
    async getFirstAsync<T>(source: string, ...params: SqlParam[]) {
      return (sqlite.prepare(source).get(...params) as T | undefined) ?? null;
    },
    async getAllAsync<T>(source: string, ...params: SqlParam[]) {
      return sqlite.prepare(source).all(...params) as T[];
    },
    async withTransactionAsync() {
      throw new Error('The golden dump only reads.');
    },
  };
  return {
    db,
    close: () => {
      sqlite.close();
      rmSync(folder, { recursive: true, force: true });
    },
  };
}

/** Sorted keys, two-space indent, integers only: the same text Dump.swift's JSONValue prints. */
function printJson(value: unknown, indent = ''): string {
  if (value === null || value === undefined) return 'null';
  if (typeof value === 'boolean') return value ? 'true' : 'false';
  if (typeof value === 'number') {
    if (!Number.isSafeInteger(value)) throw new Error(`The dump prints integers only, got ${value}.`);
    return String(value);
  }
  if (typeof value === 'string') return JSON.stringify(value);
  const inner = `${indent}  `;
  if (Array.isArray(value)) {
    if (value.length === 0) return '[]';
    return `[\n${value.map((item) => inner + printJson(item, inner)).join(',\n')}\n${indent}]`;
  }
  if (typeof value === 'object') {
    const entries = Object.entries(value).filter(([, item]) => item !== undefined);
    if (entries.length === 0) return '{}';
    entries.sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0));
    return `{\n${entries.map(([key, item]) => `${inner}${JSON.stringify(key)}: ${printJson(item, inner)}`).join(',\n')}\n${indent}}`;
  }
  throw new Error(`The dump can't print ${typeof value}.`);
}

function splitEntries(entries: HouseholdEntry[]) {
  return entries.map(({ memberId, currency, split }) => ({ memberId, currency, split }));
}

async function householdDump(db: Database, months: Month[]) {
  const household = await getHousehold(db);
  const entries = await listHouseholdEntries(db);
  const candidates = await listHouseholdCandidates(db);
  const outgoing = await collectOutgoing(db);
  if (!household) return { household: null, entries, candidates, outgoing };
  const me = household.myMemberId;
  const byMonth = [];
  for (const month of months) {
    const monthEntries = await listHouseholdEntries(db, { month });
    const spending = spendingOf((await loadTransactionsOverview(db, { month })).transactions);
    const breakdowns: Record<string, unknown> = {};
    for (const [name, rates] of RATE_SETTINGS) {
      const paidMinor = summarizeInHomeCurrency(spending, rates).totalMinor;
      breakdowns[name] = monthBreakdown(paidMinor, splitEntries(monthEntries), splitEntries(entries), me, rates);
    }
    byMonth.push({
      month,
      entries: monthEntries,
      shareAdjustments: shareAdjustments(splitEntries(monthEntries), me),
      breakdowns,
    });
  }
  return {
    household,
    ratioText: describeRatio(household),
    entries,
    balances: outstandingBalances(splitEntries(entries), me),
    byMonth,
    candidates,
    outgoing,
  };
}

async function goldenDump(db: Database, now: Date) {
  const today = maldivesToday(now);
  const allTransactions = await listTransactions(db);
  const months = [...new Set([...allTransactions.map((t) => monthOf(t.occurredAt)), monthOf(today)])].sort().reverse();

  const overviews = [];
  for (const month of months) {
    for (const source of SOURCES) {
      overviews.push({ month, source: source ?? null, overview: await loadTransactionsOverview(db, { month, source }) });
    }
  }

  const searches = [];
  for (const term of SEARCH_TERMS) {
    searches.push({ term, overview: await loadTransactionsOverview(db, { search: term }) });
  }

  const details = [];
  for (const transaction of allTransactions) {
    details.push({
      id: transaction.id,
      detail: await getTransactionDetail(db, transaction.id),
      fullDateTime: fullDateTime(transaction.occurredAt),
      householdState: await transactionHouseholdState(db, transaction.id),
      repayments: transaction.lending ? await listRepayments(db, transaction.id) : null,
    });
  }

  const spending = [];
  for (const month of months) {
    const { transactions } = await loadTransactionsOverview(db, { month });
    const monthSpending = spendingOf(transactions);
    const byRates: Record<string, unknown> = {};
    for (const [name, rates] of RATE_SETTINGS) {
      const summary = summarizeInHomeCurrency(monthSpending, rates);
      byRates[name] = {
        totalsByGroup: homeCurrencyTotalsByGroup(monthSpending, rates),
        summary,
        totalText: formatAmount(summary.totalMinor),
        homeCurrencyTotal: homeCurrencyTotal(monthSpending, rates),
      };
    }
    const sections = groupByDay(transactions);
    spending.push({
      month,
      title: monthTitle(month, today),
      spending: monthSpending,
      byRates,
      daySections: sections,
      dayTitles: sections.map((section) => ({
        date: section.date,
        title: dayTitle(section.date, today),
        totals: section.totals.map(formatMoney),
      })),
    });
  }

  const lendings = await listTransactions(db, { onlyLending: true });
  const owed = lendings.filter((t) => t.lending && t.lending.owedMinor > 0);
  const repaid = lendings.filter((t) => t.lending?.owedMinor === 0);
  const homeOwed: Record<string, number> = {};
  for (const [name, rates] of RATE_SETTINGS) {
    homeOwed[name] = homeCurrencyTotal(
      owed.map(({ currency, lending }) => ({ currency, amountMinor: lending?.owedMinor ?? 0 })),
      rates,
    );
  }

  const cashMerchants: string[] = [];
  for (const transaction of allTransactions) {
    if (transaction.kind === 'cash' && !cashMerchants.includes(transaction.merchant)) cashMerchants.push(transaction.merchant);
  }
  const lastCashCategory = [];
  for (const merchant of cashMerchants) lastCashCategory.push({ merchant, category: await lastCashCategoryFor(db, merchant) });

  const smsRows = await db.getAllAsync<{ id: number; body: string; receivedAt: string; wasPasted: number }>(
    'SELECT id, body, received_at AS receivedAt, was_pasted AS wasPasted FROM sms_messages ORDER BY id',
  );
  const parsedSms = smsRows.map(({ id, body, receivedAt, wasPasted }) => {
    const received = new Date(receivedAt);
    const validity = Number.isNaN(received.getTime()) ? null : passwordValidity(body, received);
    return {
      id,
      receivedAt,
      wasPasted: Boolean(wasPasted),
      card: parseCardTransactionSms(body),
      transfer: parseTransferSms(body),
      cardPassword: parseCardPasswordSms(body),
      possibleTransferBank: possibleTransferBank(body),
      isIgnored: isIgnoredSms(body),
      passwordValidity: validity && {
        issuedAt: validity.issuedAt.toISOString(),
        expiresAt: validity.expiresAt.toISOString(),
      },
    };
  });

  return {
    now: now.toISOString(),
    today,
    months,
    overviews,
    searches,
    details,
    unrecognizedSms: await listUnrecognizedSms(db),
    smsToReview: await listSmsToReview(db),
    parsedSms,
    lending: {
      transactions: lendings,
      owedIds: owed.map((t) => t.id),
      repaidIds: repaid.map((t) => t.id),
      homeOwed,
    },
    capturePurchases: await listSmsPurchasesSince(db, new Date(0)),
    household: await householdDump(db, months),
    spending,
    usedCurrencies: await listUsedCurrencies(db),
    lastCashCategory,
  };
}

it('prints the golden dump of SPENTRY_DUMP_DB', async () => {
  const input = process.env.SPENTRY_DUMP_DB;
  const nowText = process.env.SPENTRY_DUMP_NOW;
  const out = process.env.SPENTRY_DUMP_OUT;
  if (!input || !nowText || !out) {
    throw new Error('Set SPENTRY_DUMP_DB, SPENTRY_DUMP_NOW (an ISO instant) and SPENTRY_DUMP_OUT.');
  }
  const now = new Date(nowText);
  if (Number.isNaN(now.getTime())) throw new Error(`SPENTRY_DUMP_NOW isn't an instant: ${nowText}`);

  const digestsBefore = fileDigests(input);
  const { db, close } = openCopy(input, process.env.SPENTRY_DUMP_WORK_DIR ?? tmpdir());
  try {
    writeFileSync(out, `${printJson(await goldenDump(db, now))}\n`);
  } finally {
    close();
  }
  if (JSON.stringify(fileDigests(input)) !== JSON.stringify(digestsBefore)) {
    throw new Error('The input files changed during the dump.');
  }
});
