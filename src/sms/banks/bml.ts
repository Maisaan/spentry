import {
  AMOUNT_PATTERN,
  type CardTransaction,
  toMaldivesIsoTime,
  toMinorUnits,
} from '../card-transaction';

const BML_CARD_PURCHASE_PATTERN = new RegExp(
  String.raw`^Transaction from (?<card>\d{4}) on (?<day>\d{2})\/(?<month>\d{2})\/(?<year>\d{2}) at (?<time>\d{2}:\d{2}:\d{2}) for (?<currency>[A-Z]{3})(?<amount>${AMOUNT_PATTERN}) at (?<merchant>.+?) was processed\.\s+Reference No:(?<ref>[^,\s]+),\s*Approval Code:(?<approval>[^.\s]+)\.$`,
);

export function parseBmlCardTransactionSms(text: string): CardTransaction | null {
  const groups = text.match(BML_CARD_PURCHASE_PATTERN)?.groups;
  if (!groups) return null;

  const occurredAt = toMaldivesIsoTime(groups.year, groups.month, groups.day, groups.time);
  const amountMinor = toMinorUnits(groups.amount);
  const merchant = groups.merchant.trim();
  if (!occurredAt || amountMinor === null || !merchant) return null;

  return {
    bank: 'BML',
    cardLast4: groups.card,
    occurredAt,
    currency: groups.currency,
    amountMinor,
    merchant,
    referenceNo: groups.ref,
    approvalCode: groups.approval,
  };
}
