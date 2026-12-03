import { describe, expect, it } from 'vitest';

import { parseCardPasswordSms } from './card-password';

describe('parseCardPasswordSms', () => {
  it('reads the amount and merchant of a card payment password', () => {
    expect(
      parseCardPasswordSms(
        ' Your One Time Password is 340421 for transaction MVR 1312.46 at STELCO. It will expire after 02/12/2026 10:35:25 MVT. Do not share your OTP\n',
      ),
    ).toEqual({ currency: 'MVR', amountMinor: 131246, merchant: 'STELCO' });
  });

  it('keeps dots inside the merchant name', () => {
    expect(
      parseCardPasswordSms(
        'Your One Time Password is 733163 for transaction USD 3.74 at AMAZON.COM. It will expire after 02/12/2026 07:11:40 MVT. Do not share your OTP',
      ),
    ).toEqual({ currency: 'USD', amountMinor: 374, merchant: 'AMAZON.COM' });
  });

  it('ignores other one-time passwords', () => {
    expect(
      parseCardPasswordSms(
        'BML Internet Banking: Your One Time Password is 566302. It will expire after use or after 11/11/2026 10:11:08 MVT.',
      ),
    ).toBeNull();
  });
});
