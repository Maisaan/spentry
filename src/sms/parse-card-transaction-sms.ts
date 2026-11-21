export type CardTransaction = {
  cardLast4: string;
  occurredAt: string;
  currency: string;
  amountMinor: number;
  merchant: string;
  merchantCountry?: string;
  transactionType?: string;
  status: string;
  referenceNo?: string;
  approvalCode: string;
};

// Bank SMS timestamps are Maldives local time, which has no DST.
const MALDIVES_UTC_OFFSET = '+05:00';

const AMOUNT = String.raw`\d{1,3}(?:,\d{3})*\.\d{2}`;

const TRANSACTION_FROM_CARD_PATTERN = new RegExp(
  String.raw`^Transaction from (?<card>\d{4}) on (?<day>\d{2})\/(?<month>\d{2})\/(?<year>\d{2}) at (?<time>\d{2}:\d{2}:\d{2}) for (?<currency>[A-Z]{3})(?<amount>${AMOUNT}) at (?<merchant>.+?) was (?<status>\w+)\.\s+Reference No:(?<ref>[^,\s]+),\s*Approval Code:(?<approval>[^.\s]+)\.$`,
);

const YOUR_TRANSACTION_FROM_MASKED_CARD_PATTERN = new RegExp(
  String.raw`^Your (?<type>[A-Z ]+?) from \*+(?<card>\d{4}) for (?<amount>${AMOUNT}) (?<currency>[A-Z]{3}) at (?<merchant>.+?)(?:, (?<country>[A-Z]{2}))? on (?<day>\d{2})\.(?<month>\d{2})\.(?<year>\d{2}) (?<time>\d{2}:\d{2}) was (?<status>\w+)(?: successfully)?\.\s+Approval Code:\s*(?<approval>[^.\s]+)\.?$`,
);

export function parseCardTransactionSms(body: string): CardTransaction | null {
  const text = body.trim();
  return parseTransactionFromCard(text) ?? parseYourTransactionFromMaskedCard(text);
}

function parseTransactionFromCard(text: string): CardTransaction | null {
  const groups = text.match(TRANSACTION_FROM_CARD_PATTERN)?.groups;
  if (!groups) return null;

  return {
    cardLast4: groups.card,
    occurredAt: toMaldivesIsoTime(groups.year, groups.month, groups.day, groups.time),
    currency: groups.currency,
    amountMinor: toMinorUnits(groups.amount),
    merchant: groups.merchant.trim(),
    status: groups.status.toLowerCase(),
    referenceNo: groups.ref,
    approvalCode: groups.approval,
  };
}

function parseYourTransactionFromMaskedCard(text: string): CardTransaction | null {
  const groups = text.match(YOUR_TRANSACTION_FROM_MASKED_CARD_PATTERN)?.groups;
  if (!groups) return null;

  return {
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

function toMaldivesIsoTime(twoDigitYear: string, month: string, day: string, time: string): string {
  return `20${twoDigitYear}-${month}-${day}T${time}${MALDIVES_UTC_OFFSET}`;
}

function toMinorUnits(amount: string): number {
  const [whole, fraction] = amount.replaceAll(',', '').split('.');
  return Number(whole) * 100 + Number(fraction);
}
