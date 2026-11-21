import { describe, expect, it } from 'vitest';

import { parseCardTransactionSms } from './parse-card-transaction-sms';

const SAMPLE =
  'Transaction from 2207 on 21/11/26 at 19:00:21 for MVR300.00 at STOCKMAN was processed. Reference No:xxxx, Approval Code:xxx.';

describe('parseCardTransactionSms', () => {
  it('parses the real sample message', () => {
    expect(parseCardTransactionSms(SAMPLE)).toEqual({
      cardLast4: '2207',
      occurredAt: '2026-11-21T19:00:21+05:00',
      currency: 'MVR',
      amountMinor: 30000,
      merchant: 'STOCKMAN',
      status: 'processed',
      referenceNo: 'xxxx',
      approvalCode: 'xxx',
    });
  });

  it('parses a real foreign-currency message with a space-padded merchant', () => {
    const sms =
      'Transaction from 2207 on 06/11/26 at 09:36:00 for USD17.99 at Netflix.com               was processed. Reference No:xxx, Approval Code:xx.';
    expect(parseCardTransactionSms(sms)).toEqual({
      cardLast4: '2207',
      occurredAt: '2026-11-06T09:36:00+05:00',
      currency: 'USD',
      amountMinor: 1799,
      merchant: 'Netflix.com',
      status: 'processed',
      referenceNo: 'xxx',
      approvalCode: 'xx',
    });
  });

  it('handles thousands separators without float rounding', () => {
    const sms = SAMPLE.replace('MVR300.00', 'MVR1,234.57');
    expect(parseCardTransactionSms(sms)?.amountMinor).toBe(123457);
  });

  it('keeps multi-word merchants, even ones containing "was"', () => {
    const sms = SAMPLE.replace('STOCKMAN', 'WAS MART MALE');
    expect(parseCardTransactionSms(sms)?.merchant).toBe('WAS MART MALE');
  });

  it('tolerates a line break between the two sentences', () => {
    const sms = SAMPLE.replace('processed. Reference', 'processed.\nReference');
    expect(parseCardTransactionSms(sms)?.referenceNo).toBe('xxxx');
  });

  it('returns null for messages in other formats', () => {
    expect(parseCardTransactionSms('Your OTP is 123456')).toBeNull();
  });
});
