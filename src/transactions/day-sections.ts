import type { StoredTransaction } from '@/db/sms-store';

import type { LocalDate } from './calendar';
import { totalsByCurrency, type CurrencyTotal } from './money';
import { spendingOf } from './spending';

export type DaySection = { date: LocalDate; totals: CurrencyTotal[]; data: StoredTransaction[] };

/** Expects transactions newest first, as the store returns them. */
export function groupByDay(transactions: StoredTransaction[]): DaySection[] {
  const sections: DaySection[] = [];
  for (const transaction of transactions) {
    const date = transaction.occurredAt.slice(0, 10);
    const current = sections.at(-1);
    if (current?.date === date) current.data.push(transaction);
    else sections.push({ date, totals: [], data: [transaction] });
  }
  for (const section of sections) section.totals = totalsByCurrency(spendingOf(section.data));
  return sections;
}
