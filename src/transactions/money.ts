import type { StoredTransaction } from '@/db/sms-store';

export const HOME_CURRENCY = 'MVR';

export type CurrencyTotal = { currency: string; amountMinor: number };

const amountFormat = new Intl.NumberFormat('en', { minimumFractionDigits: 2, maximumFractionDigits: 2 });

const roundedAmountFormat = new Intl.NumberFormat('en', { maximumFractionDigits: 0 });

export function formatAmount(amountMinor: number): string {
  return amountFormat.format(amountMinor / 100);
}

/** To the nearest whole unit, for compact summaries. */
export function formatRoundedAmount(amountMinor: number): string {
  return roundedAmountFormat.format(Math.round(amountMinor / 100));
}

/** Home-currency amounts go unlabelled; every other currency is named. */
export function formatMoney({ currency, amountMinor }: CurrencyTotal): string {
  return currency === HOME_CURRENCY ? formatAmount(amountMinor) : `${currency} ${formatAmount(amountMinor)}`;
}

export function totalsByCurrency(transactions: Pick<StoredTransaction, 'currency' | 'amountMinor'>[]): CurrencyTotal[] {
  const totals = new Map<string, number>();
  for (const { currency, amountMinor } of transactions) {
    totals.set(currency, (totals.get(currency) ?? 0) + amountMinor);
  }
  return [...totals]
    .map(([currency, amountMinor]) => ({ currency, amountMinor }))
    .sort((a, b) => homeCurrencyFirst(a.currency, b.currency));
}

export function homeCurrencyTotal(transactions: Pick<StoredTransaction, 'currency' | 'amountMinor'>[]): number {
  return transactions.reduce(
    (sum, { currency, amountMinor }) => (currency === HOME_CURRENCY ? sum + amountMinor : sum),
    0,
  );
}

function homeCurrencyFirst(a: string, b: string): number {
  if (a === HOME_CURRENCY) return -1;
  if (b === HOME_CURRENCY) return 1;
  return a.localeCompare(b);
}
