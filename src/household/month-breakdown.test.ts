import { describe, expect, it } from 'vitest';

import type { SplitEntry } from './balances';
import { monthBreakdown } from './month-breakdown';

const half = (amountMinor: number, paid: string[] = []) => ({
  ratio: { a: 5000, b: 5000 },
  shares: { a: amountMinor / 2, b: amountMinor / 2 },
  paid,
});

describe('month breakdown', () => {
  it('turns what you paid into your share, and counts what is still owed either way', () => {
    const month: SplitEntry[] = [
      { memberId: 'a', currency: 'MVR', split: half(60000, ['b']) },
      { memberId: 'b', currency: 'MVR', split: half(30000) },
      { memberId: 'a', currency: 'USD', split: half(2000) },
    ];
    const earlier: SplitEntry[] = [{ memberId: 'a', currency: 'MVR', split: half(10000) }];

    expect(monthBreakdown(100000, month, [...month, ...earlier], 'a', new Map([['USD', 15.42]]))).toEqual({
      paidMinor: 100000,
      myShareMinor: 100000 - 30000 + 15000 - 15420,
      owedToMeMinor: 15420 + 5000,
      iOweMinor: 15000,
    });
  });
});
