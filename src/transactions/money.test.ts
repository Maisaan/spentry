import { describe, expect, it } from 'vitest';

import { formatMoney, homeCurrencyTotal, totalsByCurrency } from './money';

describe('money', () => {
  it('totals each currency separately, home currency first', () => {
    const totals = totalsByCurrency([
      { currency: 'USD', amountMinor: 1799 },
      { currency: 'MVR', amountMinor: 30000 },
      { currency: 'EUR', amountMinor: 500 },
      { currency: 'MVR', amountMinor: 136700 },
    ]);
    expect(totals).toEqual([
      { currency: 'MVR', amountMinor: 166700 },
      { currency: 'EUR', amountMinor: 500 },
      { currency: 'USD', amountMinor: 1799 },
    ]);
  });

  it('labels only foreign currencies', () => {
    expect(formatMoney({ currency: 'MVR', amountMinor: 147601 })).toBe('1,476.01');
    expect(formatMoney({ currency: 'USD', amountMinor: 1799 })).toBe('USD 17.99');
  });

  it('adds up home-currency spending only', () => {
    expect(
      homeCurrencyTotal([
        { currency: 'MVR', amountMinor: 30000 },
        { currency: 'USD', amountMinor: 1799 },
        { currency: 'MVR', amountMinor: 4200 },
      ]),
    ).toBe(34200);
  });
});
