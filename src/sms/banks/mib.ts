import { AMOUNT_PATTERN, type CardTransaction, toMaldivesIsoTime, toMinorUnits } from '../card-transaction';

const MIB_CARD_TRANSACTION_PATTERN = new RegExp(
  String.raw`^Your (?<type>[A-Z ]+?) from \*+(?<card>\d{4}) for (?<amount>${AMOUNT_PATTERN}) (?<currency>[A-Z]{3}) at (?<merchant>.+?)(?:, (?<country>[A-Z]{2}))? on (?<day>\d{2})\.(?<month>\d{2})\.(?<year>\d{2}) (?<time>\d{2}:\d{2}) was (?<status>\w+)(?: successfully)?\.\s+Approval Code:\s*(?<approval>[^.\s]+)\.?$`,
);

export function parseMibCardTransactionSms(text: string): CardTransaction | null {
  const groups = text.match(MIB_CARD_TRANSACTION_PATTERN)?.groups;
  if (!groups) return null;

  return {
    bank: 'MIB',
    cardLast4: groups.card,
    occurredAt: toMaldivesIsoTime(groups.year, groups.month, groups.day, `${groups.time}:00`),
    currency: groups.currency,
    amountMinor: toMinorUnits(groups.amount),
    merchant: groups.merchant.trim(),
    merchantCountry: groups.country,
    transactionType: groups.type,
    status: groups.status.toLowerCase(),
    approvalCode: groups.approval,
  };
}
