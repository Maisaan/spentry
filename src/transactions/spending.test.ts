import { describe, expect, it } from 'vitest';

import { homeCurrencyTotalsByGroup, spendingOf } from './spending';

const owing = (owedMinor: number, returnedMinor: number) => ({ owedMinor, returnedMinor, lastReturnedAt: null });

describe('spendingOf', () => {
  it('counts purchases and transfers in every currency', () => {
    expect(
      spendingOf([
        { category: 'food', currency: 'MVR', amountMinor: 500, loan: null, isSelfTransfer: false },
        { category: 'transfers', currency: 'MVR', amountMinor: 700000, loan: null, isSelfTransfer: false },
        { category: 'subscriptions', currency: 'USD', amountMinor: 1799, loan: null, isSelfTransfer: false },
      ]),
    ).toEqual([
      { group: 'food', currency: 'MVR', amountMinor: 500 },
      { group: 'transfers', currency: 'MVR', amountMinor: 700000 },
      { group: 'subscriptions', currency: 'USD', amountMinor: 1799 },
    ]);
  });

  it('leaves out transfers between your own accounts', () => {
    expect(
      spendingOf([
        { category: 'transfers', currency: 'MVR', amountMinor: 700000, loan: null, isSelfTransfer: true },
        { category: 'food', currency: 'MVR', amountMinor: 500, loan: null, isSelfTransfer: false },
      ]),
    ).toEqual([{ group: 'food', currency: 'MVR', amountMinor: 500 }]);
  });

  it('counts a loan for what is still owed, whatever its category', () => {
    expect(
      spendingOf([
        { category: 'transfers', currency: 'MVR', amountMinor: 1000000, loan: owing(1000000, 0), isSelfTransfer: false },
        { category: 'food', currency: 'MVR', amountMinor: 20000, loan: owing(6000, 14000), isSelfTransfer: false },
      ]),
    ).toEqual([
      { group: 'loans', currency: 'MVR', amountMinor: 1000000 },
      { group: 'loans', currency: 'MVR', amountMinor: 6000 },
    ]);
  });

  it('drops a loan once it is fully repaid', () => {
    expect(spendingOf([{ category: 'transfers', currency: 'MVR', amountMinor: 1000000, loan: owing(0, 1000000), isSelfTransfer: false }])).toEqual(
      [],
    );
  });
});

describe('homeCurrencyTotalsByGroup', () => {
  it('sums home-currency spending per group, largest first, leaving other currencies out', () => {
    expect(
      homeCurrencyTotalsByGroup([
        { group: 'food', currency: 'MVR', amountMinor: 500 },
        { group: 'loans', currency: 'MVR', amountMinor: 2000 },
        { group: 'food', currency: 'MVR', amountMinor: 700 },
        { group: 'subscriptions', currency: 'USD', amountMinor: 1799 },
      ], new Map()),
    ).toEqual([
      { group: 'loans', amountMinor: 2000 },
      { group: 'food', amountMinor: 1200 },
    ]);
  });

  it('adds in foreign spending converted at its rate', () => {
    expect(
      homeCurrencyTotalsByGroup(
        [
          { group: 'food', currency: 'MVR', amountMinor: 500 },
          { group: 'subscriptions', currency: 'USD', amountMinor: 1000 },
          { group: 'food', currency: 'USD', amountMinor: 100 },
        ],
        new Map([['USD', 15.42]]),
      ),
    ).toEqual([
      { group: 'subscriptions', amountMinor: 15420 },
      { group: 'food', amountMinor: 2042 },
    ]);
  });
});
