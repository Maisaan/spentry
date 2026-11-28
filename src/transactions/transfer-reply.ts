import { toMinorUnits } from '@/sms/card-transaction';

import { HOME_CURRENCY } from './money';

export type TransferDetails = { recipient: string; currency: string; amountMinor: number };

const AMOUNT = String.raw`(?:\d{1,3}(?:,\d{3})+|\d+)(?:\.\d{1,2})?`;
const AMOUNT_WITH_CURRENCY = String.raw`(?:([A-Za-z]{3})\s*)?(${AMOUNT})(?:\s*([A-Za-z]{3}))?`;
const AMOUNT_ONLY = new RegExp(`^${AMOUNT_WITH_CURRENCY}$`);

/** Reads replies like `Ali, 500`, `Ali Mohamed, 1,250.50` or `Netflix, USD 17.99`. */
export function parseTransferReply(reply: string): TransferDetails | null {
  // Amounts can contain commas too, so try each comma as the name/amount split, leftmost first.
  for (let comma = reply.indexOf(','); comma !== -1; comma = reply.indexOf(',', comma + 1)) {
    const recipient = reply.slice(0, comma).trim();
    const amount = parseAmount(reply.slice(comma + 1));
    if (recipient && amount) return { recipient, ...amount };
  }
  return null;
}

/** Reads `500`, `1,250.50`, `USD 20` or `20 USD`; a bare amount is in `defaultCurrency`. */
export function parseAmount(
  text: string,
  defaultCurrency = HOME_CURRENCY,
): Omit<TransferDetails, 'recipient'> | null {
  const match = text.trim().match(AMOUNT_ONLY);
  if (!match) return null;
  const [, currencyBefore, amount, currencyAfter] = match;
  if (currencyBefore && currencyAfter) return null;

  const [whole, fraction = ''] = amount.split('.');
  const amountMinor = toMinorUnits(`${whole}.${fraction.padEnd(2, '0')}`);
  if (!amountMinor) return null;
  return { currency: (currencyBefore ?? currencyAfter ?? defaultCurrency).toUpperCase(), amountMinor };
}
