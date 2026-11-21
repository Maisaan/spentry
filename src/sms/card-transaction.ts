export type Bank = 'BML' | 'MIB';

export type CardTransaction = {
  bank: Bank;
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

export const AMOUNT_PATTERN = String.raw`\d{1,3}(?:,\d{3})*\.\d{2}`;

export function toMaldivesIsoTime(
  twoDigitYear: string,
  month: string,
  day: string,
  time: string,
): string {
  return `20${twoDigitYear}-${month}-${day}T${time}${MALDIVES_UTC_OFFSET}`;
}

export function toMinorUnits(amount: string): number {
  const [whole, fraction] = amount.replaceAll(',', '').split('.');
  return Number(whole) * 100 + Number(fraction);
}
