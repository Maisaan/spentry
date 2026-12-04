import { describe, expect, it } from 'vitest';

import { isIgnoredSms } from './ignored-sms';
import { parseTransferSms } from './parse-transfer-sms';

const FUND_TRANSFER =
  'Fund Transfer from your account 90103***91000 for MVR 1.00 was processed on 04/12/2026 18:08:29. Ref. no. 123-456';
const FAVARA_TRANSFER =
  'Favara Transfer from your account 90403***91000 for MVR 1,250.50 was processed on 04/12/2026 18:07:54. Ref. no. 789-01';

describe('parseTransferSms', () => {
  it('reads an MIB fund transfer', () => {
    expect(parseTransferSms(` ${FUND_TRANSFER}\n`)).toEqual({
      bank: 'MIB',
      occurredAt: '2026-12-04T18:08:29+05:00',
      currency: 'MVR',
      amountMinor: 100,
      referenceNo: '123-456',
    });
  });

  it('reads an MIB Favara transfer to another bank', () => {
    expect(parseTransferSms(FAVARA_TRANSFER)).toMatchObject({ amountMinor: 125050, referenceNo: '789-01' });
  });

  it('ignores other messages', () => {
    expect(parseTransferSms(`Fwd: ${FUND_TRANSFER}`)).toBeNull();
    expect(parseTransferSms(FUND_TRANSFER.replace('04/12/2026', '31/02/2026'))).toBeNull();
  });
});

describe('isIgnoredSms', () => {
  it('ignores MIB one-time passwords, which MIB follows with the transfer itself', () => {
    expect(isIgnoredSms('Your FaisaMobile OTP is 123456\n\nPlease don’t share it with anybody.')).toBe(true);
    expect(isIgnoredSms(FUND_TRANSFER)).toBe(false);
  });
});
