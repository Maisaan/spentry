import { describe, expect, it } from 'vitest';

import { guessCategory } from './categories';

describe('guessCategory', () => {
  it.each([
    ['SUPERMART', 'groceries'],
    ['ADK PHARMACY 19', 'health'],
    ['Netflix.com', 'subscriptions'],
    ['DHIRAAGU', 'bills'],
    ['SEAGULL CAFE', 'food'],
    ['STO PETROL', 'transport'],
    ['BABY MART', 'baby'],
    ['STOCKMAN', 'other'],
  ])('files %s under %s', (merchant, category) => {
    expect(guessCategory(merchant)).toBe(category);
  });
});
