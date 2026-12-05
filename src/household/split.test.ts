import { describe, expect, it } from 'vitest';

import { effectiveRatio, equalRatio, isCompleteRatio, parseSplit, splitAmount } from './split';

describe('household split', () => {
  it('splits by ratio and hands leftover laari to the largest remainders, then the lower id', () => {
    expect(splitAmount(10001, { a: 5000, b: 5000 })).toEqual({ a: 5001, b: 5000 });
    expect(splitAmount(10000, { a: 3333, b: 3333, c: 3334 })).toEqual({ a: 3333, b: 3333, c: 3334 });
    expect(splitAmount(100, { b: 6000, a: 4000 })).toEqual({ a: 40, b: 60 });
    expect(splitAmount(1, { a: 5000, b: 5000 })).toEqual({ a: 1, b: 0 });
  });

  it('always adds up to the amount, including zero', () => {
    for (const amount of [0, 1, 7, 99, 12345, 999999]) {
      const shares = splitAmount(amount, { a: 3333, b: 3333, c: 3334 });
      expect(Object.values(shares).reduce((sum, share) => sum + share, 0)).toBe(amount);
    }
  });

  it('gives an equal ratio that sums to the whole', () => {
    expect(equalRatio(['b', 'a', 'c'])).toEqual({ a: 3334, b: 3333, c: 3333 });
    expect(equalRatio(['a', 'b'])).toEqual({ a: 5000, b: 5000 });
  });

  it('uses the saved ratio only while it covers exactly the current members', () => {
    expect(isCompleteRatio({ a: 6000, b: 4000 }, ['a', 'b'])).toBe(true);
    expect(effectiveRatio({ a: 6000, b: 4000 }, ['a', 'b'])).toEqual({ a: 6000, b: 4000 });
    expect(effectiveRatio({ a: 6000, b: 4000 }, ['a', 'b', 'c'])).toEqual(equalRatio(['a', 'b', 'c']));
    expect(effectiveRatio({ a: 6000, b: 3000 }, ['a', 'b'])).toEqual({ a: 5000, b: 5000 });
  });

  it('reads a stored split and refuses one it doesn’t understand', () => {
    const split = { ratio: { a: 5000, b: 5000 }, shares: { a: 50, b: 50 }, paid: ['b'] };
    expect(parseSplit(JSON.stringify(split))).toEqual(split);
    expect(parseSplit(null)).toBeNull();
    expect(() => parseSplit('{"ratio":{"a":"half"},"shares":{},"paid":[]}')).toThrow();
  });
});
