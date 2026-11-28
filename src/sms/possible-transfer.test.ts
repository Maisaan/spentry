import { describe, expect, it } from 'vitest';

import { possibleTransferBank } from './possible-transfer';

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
