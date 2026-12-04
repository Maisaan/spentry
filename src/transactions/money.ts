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

/** Home-currency units per one unit of each foreign currency. */
export type ConversionRates = ReadonlyMap<string, number>;

export const NO_CONVERSION_RATES: ConversionRates = new Map();

export function toHomeCurrency({ currency, amountMinor }: CurrencyTotal, rates: ConversionRates): number | null {
  if (currency === HOME_CURRENCY) return amountMinor;
  const rate = rates.get(currency);
  return rate === undefined ? null : Math.round(amountMinor * rate);
}

/** Spending in the home currency plus every foreign currency that has a conversion rate. */
export function homeCurrencyTotal(
  transactions: Pick<StoredTransaction, 'currency' | 'amountMinor'>[],
  rates: ConversionRates,
): number {
  return summarizeInHomeCurrency(transactions, rates).totalMinor;
}

export type ConvertedTotal = CurrencyTotal & { homeAmountMinor: number; rate: number | null };

export type HomeCurrencySummary = {
  totalMinor: number;
  convertedTotals: ConvertedTotal[];
  unconvertedTotals: CurrencyTotal[];
};

export function summarizeInHomeCurrency(
  transactions: Pick<StoredTransaction, 'currency' | 'amountMinor'>[],
  rates: ConversionRates,
): HomeCurrencySummary {
  const convertedTotals: ConvertedTotal[] = [];
  const unconvertedTotals: CurrencyTotal[] = [];
  for (const total of totalsByCurrency(transactions)) {
    const homeAmountMinor = toHomeCurrency(total, rates);
    if (homeAmountMinor === null) unconvertedTotals.push(total);
    else convertedTotals.push({ ...total, homeAmountMinor, rate: rates.get(total.currency) ?? null });
  }
  return {
    totalMinor: convertedTotals.reduce((sum, total) => sum + total.homeAmountMinor, 0),
    convertedTotals,
    unconvertedTotals,
  };
}

export function parseConversionRate(text: string): number | null {
  const trimmed = text.trim();
  if (!/^\d+(\.\d+)?$/.test(trimmed)) return null;
  const rate = Number(trimmed);
  return rate > 0 ? rate : null;
}

const rateFormat = new Intl.NumberFormat('en', { maximumFractionDigits: 6 });

export function formatConversionRate(rate: number): string {
  return rateFormat.format(rate);
}

function homeCurrencyFirst(a: string, b: string): number {
  if (a === HOME_CURRENCY) return -1;
  if (b === HOME_CURRENCY) return 1;
  return a.localeCompare(b);
}
