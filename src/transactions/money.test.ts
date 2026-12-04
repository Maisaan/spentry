import { describe, expect, it } from 'vitest';

import {
  formatMoney,
  homeCurrencyTotal,
  NO_CONVERSION_RATES,
  parseConversionRate,
  summarizeInHomeCurrency,
  totalsByCurrency,
} from './money';

const USD_AT_15_42 = new Map([['USD', 15.42]]);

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

  it('adds up home-currency spending only when no rates are set', () => {
    expect(
      homeCurrencyTotal(
        [
          { currency: 'MVR', amountMinor: 30000 },
          { currency: 'USD', amountMinor: 1799 },
          { currency: 'MVR', amountMinor: 4200 },
        ],
        NO_CONVERSION_RATES,
      ),
    ).toBe(34200);
  });

  it('converts foreign currencies that have a rate into the home-currency total', () => {
    expect(
      summarizeInHomeCurrency(
        [
          { currency: 'MVR', amountMinor: 30000 },
          { currency: 'USD', amountMinor: 1000 },
          { currency: 'USD', amountMinor: 799 },
          { currency: 'EUR', amountMinor: 500 },
        ],
        USD_AT_15_42,
      ),
    ).toEqual({
      totalMinor: 30000 + 27741,
      convertedTotals: [
        { currency: 'MVR', amountMinor: 30000, homeAmountMinor: 30000, rate: null },
        { currency: 'USD', amountMinor: 1799, homeAmountMinor: 27741, rate: 15.42 },
      ],
      unconvertedTotals: [{ currency: 'EUR', amountMinor: 500 }],
    });
  });

  it('reads a positive conversion rate and rejects anything else', () => {
    expect(parseConversionRate(' 15.42 ')).toBe(15.42);
    expect(parseConversionRate('15')).toBe(15);
    expect(parseConversionRate('')).toBeNull();
    expect(parseConversionRate('0')).toBeNull();
    expect(parseConversionRate('15.')).toBeNull();
    expect(parseConversionRate('-1')).toBeNull();
    expect(parseConversionRate('1,000')).toBeNull();
  });
});
