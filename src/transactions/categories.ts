export const CATEGORIES = [
  { id: 'groceries', label: 'Groceries', symbol: 'cart.fill', color: '#34C759' },
  { id: 'food', label: 'Food & drink', symbol: 'fork.knife', color: '#FF9500' },
  { id: 'shopping', label: 'Shopping', symbol: 'bag.fill', color: '#AF52DE' },
  { id: 'health', label: 'Health', symbol: 'cross.case.fill', color: '#FF2D55' },
  { id: 'transport', label: 'Transport', symbol: 'car.fill', color: '#007AFF' },
  { id: 'bills', label: 'Bills', symbol: 'bolt.fill', color: '#FFCC00' },
  { id: 'subscriptions', label: 'Subscriptions', symbol: 'play.rectangle.fill', color: '#5856D6' },
  { id: 'transfers', label: 'Transfers', symbol: 'arrow.left.arrow.right', color: '#30B0C7' },
  { id: 'other', label: 'Other', symbol: 'square.grid.2x2.fill', color: '#8E8E93' },
] as const;

export type Category = (typeof CATEGORIES)[number];
export type CategoryId = Category['id'];

const CATEGORY_BY_ID = new Map<string, Category>(CATEGORIES.map((category) => [category.id, category]));

export function categoryById(id: CategoryId): Category {
  return CATEGORY_BY_ID.get(id) ?? CATEGORIES[CATEGORIES.length - 1];
}

export function isCategoryId(value: string): value is CategoryId {
  return CATEGORY_BY_ID.has(value);
}

// First match wins, so the more specific patterns come first. Names are as the bank writes them.
const MERCHANT_RULES: [RegExp, CategoryId][] = [
  [/NETFLIX|SPOTIFY|APPLE\.COM|ICLOUD|YOUTUBE|DISNEY|OPENAI|CHATGPT|ANTHROPIC|CLAUDE\.AI/i, 'subscriptions'],
  [/PHARM|CLINIC|HOSPITAL|MEDIC|DENTAL|HEALTH|ADK|IGMH|TREE TOP/i, 'health'],
  [/DHIRAAGU|OOREDOO|STELCO|FENAKA|MWSC|ELECTRIC|WATER|INTERNET/i, 'bills'],
  [/FUEL|PETROL|TAXI|FERRY|PARKING|UBER|AIRPORT|MACL/i, 'transport'],
  [/CAFE|COFFEE|RESTAURANT|BAKERY|PIZZA|BURGER|GRILL|KITCHEN|FOOD|EATERY|DINER/i, 'food'],
  [/MART|SUPERMARKET|GROCER|FRESH|MARKET|AGORA|REDWAVE|\bSTO\b/i, 'groceries'],
];

export function guessCategory(merchantInSms: string): CategoryId {
  return MERCHANT_RULES.find(([pattern]) => pattern.test(merchantInSms))?.[1] ?? 'other';
}
