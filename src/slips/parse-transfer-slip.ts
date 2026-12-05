import { toMaldivesIsoTime, toMinorUnits, type Bank } from '@/sms/card-transaction';

/** A line of text found in an image; positions are fractions of the image size, from the top left. */
export type RecognizedLine = { text: string; left: number; top: number; width: number; height: number };

export type TransferSlip = {
  bank: Bank;
  /** Maldives local time, like the timestamps parsed from bank SMS. */
  occurredAt: string;
  currency: string;
  amountMinor: number;
  recipient: string | null;
  /** Every id the slip prints. The same transfer's fresh and history slips can print different ones. */
  references: string[];
  /** The slip names you as both sender and receiver. */
  isSelfTransfer: boolean;
  /** A history slip of money coming in rather than going out. */
  isIncoming: boolean;
  isSuccessful: boolean;
  /** The slip's text, laid out label by label, kept with the transfer. */
  text: string;
};

type FieldName =
  | 'status'
  | 'transactionId'
  | 'reference'
  | 'transactionDate'
  | 'postDate'
  | 'processedDate'
  | 'from'
  | 'to'
  | 'amount'
  | 'description'
  | 'message'
  | 'bank'
  | 'transactionType'
  | 'remarks';

const FIELD_LABELS: Record<string, FieldName> = {
  status: 'status',
  'transaction id': 'transactionId',
  'transaction#': 'transactionId',
  'transaction #': 'transactionId',
  reference: 'reference',
  'transaction date': 'transactionDate',
  'post date': 'postDate',
  'processed date': 'processedDate',
  from: 'from',
  to: 'to',
  amount: 'amount',
  description: 'description',
  message: 'message',
  bank: 'bank',
  'transaction type': 'transactionType',
  remarks: 'remarks',
};

// Slips print labels flush left and values to their right.
const LABEL_COLUMN_END = 0.25;

type Row = { text: string; center: number };
type Field = { name: FieldName; label: string; center: number; lines: RecognizedLine[]; rows: Row[] };

export function parseTransferSlip(lines: RecognizedLine[]): TransferSlip | null {
  const { header, fields } = layOut(lines);
  // MIB slips name the recipient's bank, which can be BML.
  const recipientBankLines = new Set(fields.find((field) => field.name === 'bank')?.lines);
  const bank = bankOf(lines.filter((line) => !recipientBankLines.has(line)));
  if (!bank) return null;

  const value = (name: FieldName) => fields.find((field) => field.name === name)?.rows.map((row) => row.text) ?? [];

  const amount = readAmount(value('amount').join(' ')) ?? readAmount(header.join(' '));
  const occurredAt = readTime(value('transactionDate').join(' '), value('description').join(' '));
  if (!amount || !occurredAt) return null;

  const isHistorySlip = fields.some((field) => field.name === 'postDate');
  const status = value('status').join(' ');
  return {
    bank,
    occurredAt,
    currency: amount.currency,
    amountMinor: amount.amountMinor,
    recipient: readRecipient(value('to'), value('description')),
    isSelfTransfer: isSamePerson(nameIn(value('from')), nameIn(value('to'))),
    references: [...value('reference'), ...value('transactionId')].map((id) => id.replace(/\s+/g, '')).filter(Boolean),
    isIncoming: isHistorySlip && !amount.isNegative,
    isSuccessful: status === '' || /success/i.test(status),
    text: [
      ...header,
      ...fields.map((field) => `${field.label}: ${field.rows.map((row) => row.text).join(' / ')}`),
    ].join('\n'),
  };
}

function bankOf(lines: RecognizedLine[]): Bank | null {
  const text = lines.map((line) => line.text).join('\n');
  if (/bank of maldives/i.test(text)) return 'BML';
  if (/maldives islamic bank/i.test(text)) return 'MIB';
  return null;
}

function layOut(lines: RecognizedLine[]): { header: string[]; fields: Field[] } {
  const labels = new Set<RecognizedLine>();
  const fields: Field[] = [];
  for (const line of lines) {
    const label = line.text.trim().replace(/:$/, '');
    const name = FIELD_LABELS[label.toLowerCase()];
    if (!name || line.left > LABEL_COLUMN_END) continue;
    labels.add(line);
    fields.push({ name, label, center: centerOf(line), lines: [], rows: [] });
  }
  fields.sort((a, b) => a.center - b.center);
  if (fields.length === 0) return { header: toRows(lines).map((row) => row.text), fields };

  const rowGap = medianGap(fields.map((field) => field.center));
  const firstLabelCenter = fields[0].center;
  const headerLines: RecognizedLine[] = [];

  for (const line of lines) {
    if (labels.has(line)) continue;
    const center = centerOf(line);
    if (center < firstLabelCenter - rowGap / 2) {
      headerLines.push(line);
      continue;
    }
    fieldFor(center, fields, rowGap)?.lines.push(line);
  }

  for (const field of fields) field.rows = toRows(field.lines);
  return { header: toRows(headerLines).map((row) => row.text), fields };
}

// A value can wrap onto lines above and below its label; the last label's value can run further down.
function fieldFor(center: number, fields: Field[], rowGap: number): Field | null {
  const nearest = fields.reduce((best, field) =>
    Math.abs(field.center - center) < Math.abs(best.center - center) ? field : best,
  );
  const distance = Math.abs(nearest.center - center);
  if (distance < rowGap * 0.6) return nearest;
  const last = fields[fields.length - 1];
  const isUnderLastLabel = nearest === last && center > last.center && distance < rowGap * 1.3;
  return isUnderLastLabel ? last : null;
}

function toRows(lines: RecognizedLine[]): Row[] {
  const sorted = [...lines].sort((a, b) => centerOf(a) - centerOf(b));
  const rows: RecognizedLine[][] = [];
  for (const line of sorted) {
    const row = rows[rows.length - 1];
    const sharesRow = row && Math.abs(centerOf(row[0]) - centerOf(line)) < Math.min(row[0].height, line.height) / 2;
    if (sharesRow) row.push(line);
    else rows.push([line]);
  }
  return rows.map((row) => ({
    text: row
      .sort((a, b) => a.left - b.left)
      .map((line) => line.text.trim())
      .join(' '),
    center: centerOf(row[0]),
  }));
}

function centerOf(line: RecognizedLine): number {
  return line.top + line.height / 2;
}

function medianGap(centers: number[]): number {
  const gaps = centers.slice(1).map((center, index) => center - centers[index]);
  if (gaps.length === 0) return 0.06;
  return [...gaps].sort((a, b) => a - b)[Math.floor(gaps.length / 2)];
}

const MINUS = '[-−–]';
const SIGNED_AMOUNT = new RegExp(
  String.raw`(${MINUS})?\s*\b([A-Z]{3})?\s*(${MINUS})?\s*(\d{1,3}(?:,\d{3})+|\d+)\.(\d{2})(?:\s*([A-Z]{3})\b)?`,
);

function readAmount(text: string): { currency: string; amountMinor: number; isNegative: boolean } | null {
  const match = text.match(SIGNED_AMOUNT);
  if (!match) return null;
  const [, minusBefore, currencyBefore, minusAfter, whole, fraction, currencyAfter] = match;
  const currency = currencyBefore ?? currencyAfter;
  const amountMinor = toMinorUnits(`${whole}.${fraction}`);
  if (!currency || !amountMinor) return null;
  return { currency, amountMinor, isNegative: Boolean(minusBefore ?? minusAfter) };
}

const MONTHS = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];
const NUMERIC_DATE = /(\d{2})\/(\d{2})\/(\d{4})(?:\s+(\d{2}):(\d{2})(?::(\d{2}))?)?/;
const NAMED_MONTH_DATE = /(\d{1,2})\s+([A-Za-z]{3})[a-z]*\s+(\d{4})(?:\s+(\d{2}):(\d{2})(?::(\d{2}))?)?/;
// BML history slips print only the date as the transaction date; the description starts with the full time.
const DESCRIPTION_TIME = /(\d{2})-(\d{2})-(\d{4})\s+(\d{2})-(\d{2})-(\d{2})/;
// A slip without a time still lands on the right day; the review sheet lets you set the time.
const UNKNOWN_TIME = ['12', '00', '00'];

function readTime(transactionDate: string, description: string): string | null {
  const described = description.match(DESCRIPTION_TIME);
  if (described) {
    const [, day, month, year, hours, minutes, seconds] = described;
    return toMaldivesIsoTime(year.slice(2), month, day, `${hours}:${minutes}:${seconds}`);
  }

  const numeric = transactionDate.match(NUMERIC_DATE);
  const named = numeric ? null : transactionDate.match(NAMED_MONTH_DATE);
  const parts = numeric ?? named;
  if (!parts) return null;
  const [, day, monthText, year, hours, minutes, seconds] = parts;
  const month = numeric ? monthText : String(MONTHS.indexOf(monthText.toLowerCase()) + 1).padStart(2, '0');
  const time = hours ? [hours, minutes, seconds ?? '00'] : UNKNOWN_TIME;
  return toMaldivesIsoTime(year.slice(2), month, day.padStart(2, '0'), time.join(':'));
}

const ACCOUNT_NUMBER = /^[\d\s•*.→-]+$/;

function nameIn(rows: string[]): string | null {
  return rows.find((row) => !ACCOUNT_NUMBER.test(row)) ?? null;
}

function isSamePerson(from: string | null, to: string | null): boolean {
  const normalize = (name: string) => name.toLowerCase().replace(/\s+/g, ' ').trim();
  return from !== null && to !== null && normalize(from) === normalize(to);
}

function readRecipient(to: string[], description: string[]): string | null {
  const name = nameIn(to);
  if (name) return name;

  const described = description
    .join(' ')
    .replace(DESCRIPTION_TIME, '')
    .replace(/internet banking|mobile banking/gi, '')
    .split(/\s+/)
    .filter((word) => word && !ACCOUNT_NUMBER.test(word))
    .join(' ');
  return described || null;
}
