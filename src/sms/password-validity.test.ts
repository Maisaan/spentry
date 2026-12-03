import { describe, expect, it } from 'vitest';

import { passwordValidity } from './password-validity';

const BML_OTP =
  'BML Internet Banking: Your One Time Password is 566302. It will expire after use or after 11/11/2026 10:11:08 MVT. Do not share your OTP.';
const CARD_OTP =
  'Your One Time Password is 340421 for transaction MVR 1312.46 at STELCO. It will expire after 02/12/2026 10:35:25 MVT. Do not share your OTP';

describe('passwordValidity', () => {
  const loggedAt = new Date('2026-11-11T05:10:00Z');

  it('reads the expiry from the SMS and counts back 2 minutes', () => {
    expect(passwordValidity(BML_OTP, loggedAt)).toEqual({
      issuedAt: new Date('2026-11-11T10:09:08+05:00'),
      expiresAt: new Date('2026-11-11T10:11:08+05:00'),
    });
  });

  it('reads the expiry from a card payment password', () => {
    expect(passwordValidity(CARD_OTP, loggedAt).expiresAt).toEqual(new Date('2026-12-02T10:35:25+05:00'));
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
