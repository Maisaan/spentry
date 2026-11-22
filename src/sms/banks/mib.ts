import {
  AMOUNT_PATTERN,
  type CardTransaction,
  toMaldivesIsoTime,
  toMinorUnits,
} from '../card-transaction';

const MIB_POS_PURCHASE_PATTERN = new RegExp(
  String.raw`^Your POS PURCHASE from \*+(?<card>\d{4}) for (?<amount>${AMOUNT_PATTERN}) (?<currency>[A-Z]{3}) at (?<merchant>.+?)(?:,\s*(?<country>[A-Z]{2}))?\s+on (?<day>\d{2})\.(?<month>\d{2})\.(?<year>\d{2}) (?<time>\d{2}:\d{2}) was processed successfully\.\s+Approval Code:\s*(?<approval>[^.\s]+)\.?$`,
);

export function parseMibCardTransactionSms(text: string): CardTransaction | null {
  const groups = text.match(MIB_POS_PURCHASE_PATTERN)?.groups;
  if (!groups) return null;

  const occurredAt = toMaldivesIsoTime(groups.year, groups.month, groups.day, `${groups.time}:00`);
  const amountMinor = toMinorUnits(groups.amount);
  const merchant = groups.merchant.trim();
  if (!occurredAt || amountMinor === null || !merchant) return null;

  return {
    bank: 'MIB',
    cardLast4: groups.card,
    occurredAt,
    currency: groups.currency,
    amountMinor,
    merchant,
    merchantCountry: groups.country,
    approvalCode: groups.approval,
  };
}
