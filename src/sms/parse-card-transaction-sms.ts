export type CardTransaction = {
  cardLast4: string;
  occurredAt: string;
  currency: string;
  amountMinor: number;
  merchant: string;
  status: string;
  referenceNo: string;
  approvalCode: string;
};

// Bank SMS timestamps are Maldives local time, which has no DST.
const MALDIVES_UTC_OFFSET = '+05:00';

const CARD_TRANSACTION_PATTERN =
  /^Transaction from (?<card>\d{4}) on (?<day>\d{2})\/(?<month>\d{2})\/(?<year>\d{2}) at (?<time>\d{2}:\d{2}:\d{2}) for (?<currency>[A-Z]{3})(?<amount>\d{1,3}(?:,\d{3})*\.\d{2}) at (?<merchant>.+?) was (?<status>\w+)\.\s+Reference No:(?<ref>[^,\s]+),\s*Approval Code:(?<approval>[^.\s]+)\.$/;

export function parseCardTransactionSms(body: string): CardTransaction | null {
  const groups = body.trim().match(CARD_TRANSACTION_PATTERN)?.groups;
  if (!groups) return null;

  return {
    cardLast4: groups.card,
    occurredAt: `20${groups.year}-${groups.month}-${groups.day}T${groups.time}${MALDIVES_UTC_OFFSET}`,
    currency: groups.currency,
    amountMinor: toMinorUnits(groups.amount),
    merchant: groups.merchant.trim(),
    status: groups.status.toLowerCase(),
    referenceNo: groups.ref,
    approvalCode: groups.approval,
  };
}

function toMinorUnits(amount: string): number {
  const [whole, fraction] = amount.replaceAll(',', '').split('.');
  return Number(whole) * 100 + Number(fraction);
}
