import { describe, expect, it } from 'vitest';

import { dayTitle, fullDateTime, maldivesToday, monthTitle, shiftMonth } from './calendar';

describe('calendar', () => {
  it('uses the Maldives date, which runs five hours ahead of UTC', () => {
    expect(maldivesToday(new Date('2026-11-30T18:59:59Z'))).toBe('2026-11-30');
    expect(maldivesToday(new Date('2026-11-30T19:00:00Z'))).toBe('2026-12-01');
  });

  it('shifts months across year boundaries', () => {
    expect(shiftMonth('2026-12', 1)).toBe('2027-01');
    expect(shiftMonth('2026-01', -1)).toBe('2025-12');
  });

  it('names months, adding the year only outside the current one', () => {
    expect(monthTitle('2026-11', '2026-11-28')).toBe('November');
    expect(monthTitle('2025-12', '2026-01-02')).toBe('December 2025');
  });

  it('names days relative to today', () => {
    expect(dayTitle('2026-11-28', '2026-11-28')).toBe('Today');
    expect(dayTitle('2026-11-30', '2026-12-01')).toBe('Yesterday');
    expect(dayTitle('2026-11-21', '2026-11-28')).toBe('Saturday, 21 Nov');
    expect(dayTitle('2025-12-31', '2026-01-05')).toBe('Wednesday, 31 Dec 2025');
  });

  it('spells out a timestamp in its own local time', () => {
    expect(fullDateTime('2026-11-21T19:00:21+05:00')).toBe('Saturday, 21 Nov 2026 at 19:00');
  });
});
