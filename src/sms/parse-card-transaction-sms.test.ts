import { describe, expect, it } from 'vitest';

import { parseCardTransactionSms } from './parse-card-transaction-sms';

const SAMPLE =
  'Transaction from 2207 on 21/11/26 at 19:00:21 for MVR300.00 at STOCKMAN was processed. Reference No:xxxx, Approval Code:xxx.';

describe('parseCardTransactionSms', () => {
  it('parses the real BML sample message', () => {
    expect(parseCardTransactionSms(SAMPLE)).toEqual({
      bank: 'BML',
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

  it('parses a real BML foreign-currency message with a space-padded merchant', () => {
    const sms =
      'Transaction from 2207 on 06/11/26 at 09:36:00 for USD17.99 at Netflix.com               was processed. Reference No:xxx, Approval Code:xx.';
    expect(parseCardTransactionSms(sms)).toEqual({
      bank: 'BML',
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

  describe('MIB', () => {
    const POS_SAMPLE =
      'Your POS PURCHASE from ***7959 for 245.00 MVR at EYDIA, MV on 17.08.26 11:57 was processed successfully. Approval Code: xxx';

    it('parses the real sample message', () => {
      expect(parseCardTransactionSms(POS_SAMPLE)).toEqual({
        bank: 'MIB',
        cardLast4: '7959',
        occurredAt: '2026-08-17T11:57:00+05:00',
        currency: 'MVR',
        amountMinor: 24500,
        merchant: 'EYDIA',
        merchantCountry: 'MV',
        transactionType: 'POS PURCHASE',
        status: 'processed',
        approvalCode: 'xxx',
      });
    });

    it('splits only the trailing country code off merchants that contain commas', () => {
      const sms = POS_SAMPLE.replace('EYDIA, MV', 'FOO, BAR PVT LTD, MV');
      expect(parseCardTransactionSms(sms)).toMatchObject({
        merchant: 'FOO, BAR PVT LTD',
        merchantCountry: 'MV',
      });
    });

    it('accepts merchants without a country code', () => {
      const sms = POS_SAMPLE.replace('EYDIA, MV', 'EYDIA');
      expect(parseCardTransactionSms(sms)).toMatchObject({ merchant: 'EYDIA' });
      expect(parseCardTransactionSms(sms)?.merchantCountry).toBeUndefined();
    });

    it('accepts a trailing period after the approval code', () => {
      expect(parseCardTransactionSms(`${POS_SAMPLE}.`)?.approvalCode).toBe('xxx');
    });
  });

  it('returns null for messages in other formats', () => {
    expect(parseCardTransactionSms('Your OTP is 123456')).toBeNull();
  });
});
