// Transaction times are Maldives local time (UTC+05:00, no DST), so "today" and months use that clock too.
const MALDIVES_OFFSET_MS = 5 * 60 * 60 * 1000;

const MONTH_NAMES = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];
const WEEKDAY_NAMES = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];

/** `YYYY-MM-DD` */
export type LocalDate = string;
/** `YYYY-MM` */
export type Month = string;

export function maldivesToday(now: Date): LocalDate {
  return new Date(now.getTime() + MALDIVES_OFFSET_MS).toISOString().slice(0, 10);
}

/** The same instant written as Maldives local time, matching the timestamps parsed from bank SMS. */
export function maldivesIsoTimestamp(instant: Date): string {
  return `${new Date(instant.getTime() + MALDIVES_OFFSET_MS).toISOString().slice(0, 19)}+05:00`;
}

export function monthOf(date: LocalDate): Month {
  return date.slice(0, 7);
}

export function shiftMonth(month: Month, delta: number): Month {
  const [year, monthNumber] = month.split('-').map(Number);
  const shifted = new Date(Date.UTC(year, monthNumber - 1 + delta, 1));
  return shifted.toISOString().slice(0, 7);
}

export function monthTitle(month: Month, today: LocalDate): string {
  const [year, monthNumber] = month.split('-');
  const name = MONTH_NAMES[Number(monthNumber) - 1];
  return year === today.slice(0, 4) ? name : `${name} ${year}`;
}

export function dayTitle(date: LocalDate, today: LocalDate): string {
  if (date === today) return 'Today';
  if (date === shiftDay(today, -1)) return 'Yesterday';

  const [year, monthNumber, day] = date.split('-').map(Number);
  const title = `${weekdayOf(year, monthNumber, day)}, ${day} ${shortMonthName(monthNumber)}`;
  return String(year) === today.slice(0, 4) ? title : `${title} ${year}`;
}

/** `2026-11-21T19:00:21+05:00` → `Saturday, 21 Nov 2026 at 19:00`, in the timestamp's own local time. */
export function fullDateTime(localIsoTime: string): string {
  const [year, monthNumber, day] = localIsoTime.slice(0, 10).split('-').map(Number);
  return `${weekdayOf(year, monthNumber, day)}, ${day} ${shortMonthName(monthNumber)} ${year} at ${localIsoTime.slice(11, 16)}`;
}

function weekdayOf(year: number, monthNumber: number, day: number): string {
  return WEEKDAY_NAMES[new Date(Date.UTC(year, monthNumber - 1, day)).getUTCDay()];
}

function shortMonthName(monthNumber: number): string {
  return MONTH_NAMES[monthNumber - 1].slice(0, 3);
}

function shiftDay(date: LocalDate, delta: number): LocalDate {
  const [year, monthNumber, day] = date.split('-').map(Number);
  return new Date(Date.UTC(year, monthNumber - 1, day + delta)).toISOString().slice(0, 10);
}
