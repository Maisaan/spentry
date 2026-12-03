import { AMOUNT_PATTERN, toMinorUnits } from './card-transaction';

// Sent when you pay online with a card; the purchase SMS normally follows within seconds.
const CARD_PASSWORD_SMS = new RegExp(
  String.raw`^Your One Time Password is \d{4,8} for transaction (?<currency>[A-Z]{3}) ?(?<amount>${AMOUNT_PATTERN}) at (?<merchant>.+?)\. It will expire after `,
);

export type CardPassword = { currency: string; amountMinor: number; merchant: string };

export function parseCardPasswordSms(body: string): CardPassword | null {
  const groups = body.trim().match(CARD_PASSWORD_SMS)?.groups;
  const amountMinor = groups && toMinorUnits(groups.amount);
  if (!groups || amountMinor == null) return null;
  return { currency: groups.currency, amountMinor, merchant: groups.merchant.trim() };
}
