import {
  AMOUNT_PATTERN,
  type CardTransaction,
  type SmsTransfer,
  toMaldivesIsoTime,
  toMinorUnits,
} from '../card-transaction';

const MIB_POS_PURCHASE_PATTERN = new RegExp(
  String.raw`^Your POS PURCHASE from \*+(?<card>\d{4}) for (?<amount>${AMOUNT_PATTERN}) (?<currency>[A-Z]{3}) at (?<merchant>.+?)(?:,\s*(?<country>[A-Z]{2}))?\s+on (?<day>\d{2})\.(?<month>\d{2})\.(?<year>\d{2}) (?<time>\d{2}:\d{2}) was processed successfully\.\s+Approval Code:\s*(?<approval>[^.\s]+)\.?$`,
);

// Covers "Fund Transfer" within MIB and "Favara Transfer" to other banks.
const MIB_TRANSFER_PATTERN = new RegExp(
  String.raw`^(?:\w+ )?Transfer from your account [\d*]+ for (?<currency>[A-Z]{3}) (?<amount>${AMOUNT_PATTERN}) was processed on (?<day>\d{2})\/(?<month>\d{2})\/20(?<year>\d{2}) (?<time>\d{2}:\d{2}:\d{2})\.\s+Ref\. no\.\s*(?<reference>\S+?)\.?$`,
);

export function parseMibTransferSms(text: string): SmsTransfer | null {
  const groups = text.match(MIB_TRANSFER_PATTERN)?.groups;
  if (!groups) return null;

  const occurredAt = toMaldivesIsoTime(groups.year, groups.month, groups.day, groups.time);
  const amountMinor = toMinorUnits(groups.amount);
  if (!occurredAt || amountMinor === null) return null;
  return { bank: 'MIB', occurredAt, currency: groups.currency, amountMinor, referenceNo: groups.reference };
}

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
