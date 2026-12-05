import type { IconsaxIconName } from '@/components/iconsax-bulk-paths';
import type { StoredTransaction } from '@/db/sms-store';

import { categoryById, type CategoryId } from './categories';
import { toHomeCurrency, type ConversionRates } from './money';

const LENDING = {
  id: 'lending',
  label: 'Lending',
  icon: 'moneySend',
  color: { light: '#008772', dark: '#00a38c' },
} as const satisfies { id: string; label: string; icon: IconsaxIconName; color: { light: string; dark: string } };

export type SpendingGroupId = CategoryId | typeof LENDING.id;

export function spendingGroupById(id: SpendingGroupId) {
  return id === LENDING.id ? LENDING : categoryById(id);
}

export type Spending = { group: SpendingGroupId; currency: string; amountMinor: number };

// A lending counts for what is still owed, so a repayment reverses it in the month it was lent.
export function spendingOf(
  transactions: Pick<StoredTransaction, 'category' | 'currency' | 'amountMinor' | 'lending' | 'isSelfTransfer'>[],
): Spending[] {
  return transactions.flatMap(({ category, currency, amountMinor, lending, isSelfTransfer }): Spending[] => {
    if (isSelfTransfer) return [];
    if (lending) return lending.owedMinor > 0 ? [{ group: LENDING.id, currency, amountMinor: lending.owedMinor }] : [];
    return [{ group: category, currency, amountMinor }];
  });
}

export type GroupTotal = { group: SpendingGroupId; amountMinor: number };

/** Spending per group in the home currency, largest first; currencies without a rate are left out. */
export function homeCurrencyTotalsByGroup(spending: Spending[], rates: ConversionRates): GroupTotal[] {
  const totals = new Map<SpendingGroupId, number>();
  for (const entry of spending) {
    const homeAmountMinor = toHomeCurrency(entry, rates);
    if (homeAmountMinor !== null) totals.set(entry.group, (totals.get(entry.group) ?? 0) + homeAmountMinor);
  }
  return [...totals]
    .map(([group, amountMinor]) => ({ group, amountMinor }))
    .sort((a, b) => b.amountMinor - a.amountMinor);
}
