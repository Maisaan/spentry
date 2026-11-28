import type { StoredTransaction } from '@/db/sms-store';

import type { CategoryId } from './categories';
import { HOME_CURRENCY } from './money';

export type CategoryTotal = { category: CategoryId; amountMinor: number };

/** Home-currency spending per category, largest first; other currencies can't be added in. */
export function homeCurrencyTotalsByCategory(
  transactions: Pick<StoredTransaction, 'category' | 'currency' | 'amountMinor'>[],
): CategoryTotal[] {
  const totals = new Map<CategoryId, number>();
  for (const { category, currency, amountMinor } of transactions) {
    if (currency === HOME_CURRENCY) totals.set(category, (totals.get(category) ?? 0) + amountMinor);
  }
  return [...totals]
    .map(([category, amountMinor]) => ({ category, amountMinor }))
    .sort((a, b) => b.amountMinor - a.amountMinor);
}
