import { parseBmlCardTransactionSms } from './banks/bml';
import { parseMibCardTransactionSms } from './banks/mib';
import type { CardTransaction } from './card-transaction';

export function parseCardTransactionSms(body: string): CardTransaction | null {
  const text = body.trim();
  return parseBmlCardTransactionSms(text) ?? parseMibCardTransactionSms(text);
}
