import { describe, expect, it } from 'vitest';

import { passwordValidity, possibleTransferBank } from './possible-transfer';

const BML_OTP =
  'BML Internet Banking: Your One Time Password is 566302. It will expire after use or after 11/11/2026 10:11:08 MVT. Do not share your OTP.';

describe('possibleTransferBank', () => {
  it('flags a BML one-time password as a possible BML transfer', () => {
    expect(possibleTransferBank(`  ${BML_OTP}\n`)).toBe('BML');
  });

  it('ignores other messages', () => {
    expect(possibleTransferBank('Your OTP for online banking is 482913.')).toBeNull();
    expect(possibleTransferBank(`Fwd: ${BML_OTP}`)).toBeNull();
  });
});

describe('passwordValidity', () => {
  const loggedAt = new Date('2026-11-11T05:10:00Z');

  it('reads the expiry from the SMS and counts back 2 minutes', () => {
    expect(passwordValidity(BML_OTP, loggedAt)).toEqual({
      issuedAt: new Date('2026-11-11T10:09:08+05:00'),
      expiresAt: new Date('2026-11-11T10:11:08+05:00'),
    });
  });

  it('falls back to when the SMS was logged if it states no valid expiry', () => {
    const noExpiry = 'BML Internet Banking: Your One Time Password is 566302. Do not share your OTP.';
    const impossibleExpiry = BML_OTP.replace('11/11/2026', '31/11/2026');
    for (const body of [noExpiry, impossibleExpiry]) {
      expect(passwordValidity(body, loggedAt)).toEqual({
        issuedAt: loggedAt,
        expiresAt: new Date('2026-11-11T05:12:00Z'),
      });
    }
  });
});
