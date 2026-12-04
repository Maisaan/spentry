import type { IconsaxIconName } from '@/components/iconsax-bulk-paths';
import type { StoredTransaction } from '@/db/sms-store';

import { categoryById, type CategoryId } from './categories';
import { toHomeCurrency, type ConversionRates } from './money';

const LOANS = {
  id: 'loans',
  label: 'Loans',
  icon: 'moneySend',
  color: { light: '#008772', dark: '#00a38c' },
} as const satisfies { id: string; label: string; icon: IconsaxIconName; color: { light: string; dark: string } };

export type SpendingGroupId = CategoryId | typeof LOANS.id;

export function spendingGroupById(id: SpendingGroupId) {
  return id === LOANS.id ? LOANS : categoryById(id);
}

export type Spending = { group: SpendingGroupId; currency: string; amountMinor: number };

// A loan counts for what is still owed, so a repayment reverses it in the month it was lent.
export function spendingOf(
  transactions: Pick<StoredTransaction, 'category' | 'currency' | 'amountMinor' | 'loan' | 'isSelfTransfer'>[],
): Spending[] {
  return transactions.flatMap(({ category, currency, amountMinor, loan, isSelfTransfer }): Spending[] => {
    if (isSelfTransfer) return [];
    if (loan) return loan.owedMinor > 0 ? [{ group: LOANS.id, currency, amountMinor: loan.owedMinor }] : [];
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
