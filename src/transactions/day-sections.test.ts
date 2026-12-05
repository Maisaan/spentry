import { describe, expect, it } from 'vitest';

import type { StoredTransaction } from '@/db/sms-store';

import { groupByDay } from './day-sections';

const transaction = (
  id: number,
  occurredAt: string,
  currency: string,
  amountMinor: number,
  lending: StoredTransaction['lending'] = null,
): StoredTransaction => ({
  id,
  kind: 'card',
  lending,
  isSelfTransfer: false,
  hasSms: true,
  householdVisibility: null,
  householdRecordName: null,
  bank: 'BML',
  cardLast4: '2207',
  occurredAt,
  currency,
  amountMinor,
  merchant: `SHOP ${id}`,
  merchantInSms: `SHOP ${id}`,
  category: 'other',
  approvalCode: 'x',
});

describe('groupByDay', () => {
  it('groups by local day and totals each day per currency', () => {
    const sections = groupByDay([
      transaction(3, '2026-11-21T19:00:21+05:00', 'MVR', 30000),
      transaction(2, '2026-11-21T08:00:00+05:00', 'USD', 1799),
      transaction(1, '2026-11-17T11:57:00+05:00', 'MVR', 24500),
    ]);

    expect(sections.map((s) => [s.date, s.data.map((t) => t.id), s.totals])).toEqual([
      ['2026-11-21', [3, 2], [{ currency: 'MVR', amountMinor: 30000 }, { currency: 'USD', amountMinor: 1799 }]],
      ['2026-11-17', [1], [{ currency: 'MVR', amountMinor: 24500 }]],
    ]);
  });

  it('totals a lending for what is still owed', () => {
    const partlyRepaid = { owedMinor: 400000, repaidMinor: 600000, lastRepaidAt: null };
    const sections = groupByDay([
      transaction(2, '2026-12-01T12:00:00+05:00', 'MVR', 1000000, partlyRepaid),
      transaction(1, '2026-12-01T09:00:00+05:00', 'MVR', 5000),
    ]);

    expect(sections[0].totals).toEqual([{ currency: 'MVR', amountMinor: 405000 }]);
  });
});
