export type Bank = 'BML' | 'MIB';

export type CardTransaction = {
  bank: Bank;
  cardLast4: string;
  occurredAt: string;
  currency: string;
  amountMinor: number;
  merchant: string;
  merchantCountry?: string;
  referenceNo?: string;
  approvalCode: string;
};

/** A transfer the bank texted; it doesn't say who received it. */
export type SmsTransfer = Pick<CardTransaction, 'bank' | 'occurredAt' | 'currency' | 'amountMinor' | 'referenceNo'>;

// Bank SMS timestamps are Maldives local time, which has no DST.
const MALDIVES_UTC_OFFSET = '+05:00';

export const AMOUNT_PATTERN = String.raw`(?:\d{1,3}(?:,\d{3})+|\d+)\.\d{2}`;

export function toMaldivesIsoTime(
  twoDigitYear: string,
  month: string,
  day: string,
  time: string,
): string | null {
  const year = 2000 + Number(twoDigitYear);
  const monthIndex = Number(month) - 1;
  const calendarDate = new Date(Date.UTC(year, monthIndex, Number(day)));
  const isRealDate =
    calendarDate.getUTCFullYear() === year &&
    calendarDate.getUTCMonth() === monthIndex &&
    calendarDate.getUTCDate() === Number(day);

  const [hours, minutes, seconds] = time.split(':').map(Number);
  const isRealTime = hours <= 23 && minutes <= 59 && seconds <= 59;

  if (!isRealDate || !isRealTime) return null;
  return `20${twoDigitYear}-${month}-${day}T${time}${MALDIVES_UTC_OFFSET}`;
}

export function toMinorUnits(amount: string): number | null {
  const [whole, fraction] = amount.replaceAll(',', '').split('.');
  const minorUnits = Number(whole) * 100 + Number(fraction);
  return Number.isSafeInteger(minorUnits) ? minorUnits : null;
}
