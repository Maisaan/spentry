import { describe, expect, it } from 'vitest';

import { outstandingBalances, shareAdjustments, type SplitEntry } from './balances';

const half = (amountMinor: number, paid: string[] = []) => ({
  ratio: { a: 5000, b: 5000 },
  shares: { a: amountMinor / 2, b: amountMinor / 2 },
  paid,
});

// The week from planning: A buys groceries and rent, B pays for dinner; coffee and AC stay individual.
const WEEK: SplitEntry[] = [
  { memberId: 'a', currency: 'MVR', split: null },
  { memberId: 'a', currency: 'MVR', split: half(60000) },
  { memberId: 'b', currency: 'MVR', split: half(30000) },
  { memberId: 'a', currency: 'MVR', split: half(400000) },
  { memberId: 'a', currency: 'MVR', split: null },
];

describe('household balances', () => {
  it('shows each side of what is owed, from either member’s phone', () => {
    expect(outstandingBalances(WEEK, 'a')).toEqual([
      { memberId: 'b', currency: 'MVR', owedToMeMinor: 230000, iOweMinor: 15000 },
    ]);
    expect(outstandingBalances(WEEK, 'b')).toEqual([
      { memberId: 'a', currency: 'MVR', owedToMeMinor: 15000, iOweMinor: 230000 },
    ]);
  });

  it('drops a share once the payer marks it paid', () => {
    const settled = WEEK.map((entry) => (entry.split ? { ...entry, split: { ...entry.split, paid: ['a', 'b'] } } : entry));
    expect(outstandingBalances(settled, 'a')).toEqual([]);
  });

  it('keeps currencies apart', () => {
    const entries: SplitEntry[] = [
      { memberId: 'a', currency: 'USD', split: half(2000) },
      { memberId: 'a', currency: 'MVR', split: half(1000) },
    ];
    expect(outstandingBalances(entries, 'a')).toEqual([
      { memberId: 'b', currency: 'USD', owedToMeMinor: 1000, iOweMinor: 0 },
      { memberId: 'b', currency: 'MVR', owedToMeMinor: 500, iOweMinor: 0 },
    ]);
  });

  it('works out how much of the month’s spending was really yours, paid or not', () => {
    const settled = WEEK.map((entry) => (entry.split ? { ...entry, split: { ...entry.split, paid: ['a', 'b'] } } : entry));
    expect(shareAdjustments(settled, 'a')).toEqual([
      { currency: 'MVR', theirShareOfMineMinor: 230000, myShareOfTheirsMinor: 15000 },
    ]);
  });
});
