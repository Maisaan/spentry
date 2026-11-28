import { describe, expect, it } from 'vitest';

import { homeCurrencyTotalsByCategory } from './category-totals';

describe('homeCurrencyTotalsByCategory', () => {
  it('sums home-currency spending per category, largest first, leaving other currencies out', () => {
    expect(
      homeCurrencyTotalsByCategory([
        { category: 'food', currency: 'MVR', amountMinor: 500 },
        { category: 'health', currency: 'MVR', amountMinor: 2000 },
        { category: 'food', currency: 'MVR', amountMinor: 700 },
        { category: 'subscriptions', currency: 'USD', amountMinor: 1799 },
      ]),
    ).toEqual([
      { category: 'health', amountMinor: 2000 },
      { category: 'food', amountMinor: 1200 },
    ]);
  });
});
