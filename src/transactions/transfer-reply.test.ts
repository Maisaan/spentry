import { describe, expect, it } from 'vitest';

import { parseAmount, parseTransferReply } from './transfer-reply';

describe('parseTransferReply', () => {
  it.each([
    ['Ali, 500', { recipient: 'Ali', currency: 'MVR', amountMinor: 50000 }],
    [' Ali Mohamed ,1,250.5 ', { recipient: 'Ali Mohamed', currency: 'MVR', amountMinor: 125050 }],
    ['Netflix, USD 17.99', { recipient: 'Netflix', currency: 'USD', amountMinor: 1799 }],
    ['Shop, 20 usd', { recipient: 'Shop', currency: 'USD', amountMinor: 2000 }],
    ['Smith, John, 500', { recipient: 'Smith, John', currency: 'MVR', amountMinor: 50000 }],
  ])('reads %j', (reply, expected) => {
    expect(parseTransferReply(reply)).toEqual(expected);
  });

  it.each(['Ali 500', ', 500', 'Ali,', 'Ali, 0', 'Ali, five hundred', 'Ali, 5.555', 'Ali, USD 5 EUR'])(
    'rejects %j',
    (reply) => {
      expect(parseTransferReply(reply)).toBeNull();
    },
  );
});

describe('parseAmount', () => {
  it('rejects badly grouped thousands', () => {
    expect(parseAmount('1,25')).toBeNull();
    expect(parseAmount('12,500')).toEqual({ currency: 'MVR', amountMinor: 1250000 });
  });

  it('keeps a bare amount in the given currency', () => {
    expect(parseAmount('18', 'USD')).toEqual({ currency: 'USD', amountMinor: 1800 });
    expect(parseAmount('MVR 18', 'USD')).toEqual({ currency: 'MVR', amountMinor: 1800 });
  });
});
