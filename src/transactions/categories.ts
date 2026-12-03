import type { IconsaxIconName } from '@/components/iconsax-bulk-paths';

type CategoryDefinition = {
  id: string;
  label: string;
  icon: IconsaxIconName;
  color: { light: string; dark: string };
};

export const CATEGORIES = [
  { id: 'groceries', label: 'Groceries', icon: 'cart', color: { light: '#218a45', dark: '#40a35c' } },
  { id: 'food', label: 'Food & drink', icon: 'reserve', color: { light: '#b36300', dark: '#ce7c22' } },
  { id: 'shopping', label: 'Shopping', icon: 'bag', color: { light: '#b95a93', dark: '#d472ac' } },
  { id: 'health', label: 'Health', icon: 'health', color: { light: '#962d36', dark: '#b1464c' } },
  { id: 'toiletries', label: 'Toiletries', icon: 'brush', color: { light: '#4b5fc4', dark: '#6476d9' } },
  { id: 'baby', label: 'Baby', icon: 'happyEmoji', color: { light: '#c8553d', dark: '#e06b51' } },
  { id: 'transport', label: 'Transport', icon: 'car', color: { light: '#0465af', dark: '#2b7ec9' } },
  { id: 'bills', label: 'Bills', icon: 'receipt', color: { light: '#9b8400', dark: '#b49d12' } },
  { id: 'subscriptions', label: 'Subscriptions', icon: 'videoPlay', color: { light: '#5f439c', dark: '#765bb6' } },
  { id: 'transfers', label: 'Transfers', icon: 'swap', color: { light: '#008495', dark: '#009dae' } },
  { id: 'other', label: 'Other', icon: 'category', color: { light: '#8E8E93', dark: '#8E8E93' } },
] as const satisfies readonly CategoryDefinition[];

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
  [/BABY/i, 'baby'],
  [/PHARM|CLINIC|HOSPITAL|MEDIC|DENTAL|HEALTH|ADK|IGMH|TREE TOP/i, 'health'],
  [/DHIRAAGU|OOREDOO|STELCO|FENAKA|MWSC|ELECTRIC|WATER|INTERNET/i, 'bills'],
  [/FUEL|PETROL|TAXI|FERRY|PARKING|UBER|AIRPORT|MACL/i, 'transport'],
  [/CAFE|COFFEE|RESTAURANT|BAKERY|PIZZA|BURGER|GRILL|KITCHEN|FOOD|EATERY|DINER/i, 'food'],
  [/MART|SUPERMARKET|GROCER|FRESH|MARKET|AGORA|REDWAVE|\bSTO\b/i, 'groceries'],
];

export function guessCategory(merchantInSms: string): CategoryId {
  return MERCHANT_RULES.find(([pattern]) => pattern.test(merchantInSms))?.[1] ?? 'other';
}
