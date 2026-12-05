import { describe, expect, it } from 'vitest';

import { describeRatio, formatPercent, parsePercent } from './ratio-text';

describe('ratio text', () => {
  it('shows basis points as short percentages', () => {
    expect(formatPercent(5000)).toBe('50');
    expect(formatPercent(3333)).toBe('33.33');
    expect(formatPercent(10000)).toBe('100');
  });

  it('reads percentages with up to two decimals, up to 100', () => {
    expect(parsePercent('60')).toBe(6000);
    expect(parsePercent(' 33.34% ')).toBe(3334);
    expect(parsePercent('100.01')).toBeNull();
    expect(parsePercent('12.345')).toBeNull();
    expect(parsePercent('')).toBeNull();
  });

  it('describes the split in member order', () => {
    const members = [
      { memberId: 'a', displayName: 'A', isHead: true, isActive: true },
      { memberId: 'b', displayName: 'B', isHead: false, isActive: true },
    ];
    expect(describeRatio({ members, ratio: { a: 6000, b: 4000 } })).toBe('60 / 40');
    expect(describeRatio({ members: members.slice(0, 1), ratio: { a: 10000 } })).toBe('Equal');
  });
});
