import { toHomeCurrency, type ConversionRates } from '@/transactions/money';

import { outstandingBalances, shareAdjustments, type SplitEntry } from './balances';

export type MonthBreakdown = { paidMinor: number; myShareMinor: number; owedToMeMinor: number; iOweMinor: number };

/** In the home currency; amounts in a currency without a rate are left out. */
export function monthBreakdown(
  paidMinor: number,
  monthEntries: readonly SplitEntry[],
  allEntries: readonly SplitEntry[],
  me: string,
  rates: ConversionRates,
): MonthBreakdown {
  const home = (currency: string, amountMinor: number) => toHomeCurrency({ currency, amountMinor }, rates) ?? 0;
  let myShareMinor = paidMinor;
  for (const adjustment of shareAdjustments(monthEntries, me)) {
    myShareMinor += home(adjustment.currency, adjustment.myShareOfTheirsMinor - adjustment.theirShareOfMineMinor);
  }
  let owedToMeMinor = 0;
  let iOweMinor = 0;
  for (const balance of outstandingBalances(allEntries, me)) {
    owedToMeMinor += home(balance.currency, balance.owedToMeMinor);
    iOweMinor += home(balance.currency, balance.iOweMinor);
  }
  return { paidMinor, myShareMinor, owedToMeMinor, iOweMinor };
}
