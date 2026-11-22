import { describe, expect, it } from 'vitest';

import { parseCardTransactionSms } from './parse-card-transaction-sms';

describe('parseCardTransactionSms', () => {
  describe('BML', () => {
    const SAMPLE =
      'Transaction from 2207 on 21/11/26 at 19:00:21 for MVR300.00 at STOCKMAN was processed. Reference No:xxxx, Approval Code:xxx.';

    it('parses the real sample message', () => {
      expect(parseCardTransactionSms(SAMPLE)).toEqual({
        bank: 'BML',
        cardLast4: '2207',
        occurredAt: '2026-11-21T19:00:21+05:00',
        currency: 'MVR',
        amountMinor: 30000,
        merchant: 'STOCKMAN',
        referenceNo: 'xxxx',
        approvalCode: 'xxx',
      });
    });

    it('parses a real foreign-currency message with a space-padded merchant', () => {
      const sms =
        'Transaction from 2207 on 06/11/26 at 09:36:00 for USD17.99 at Netflix.com               was processed. Reference No:xxx, Approval Code:xx.';
      expect(parseCardTransactionSms(sms)).toMatchObject({
        currency: 'USD',
        amountMinor: 1799,
        merchant: 'Netflix.com',
      });
    });

    it('parses a real message with an ungrouped four-digit amount', () => {
      const sms =
        'Transaction from 2207 on 21/11/26 at 18:13:28 for MVR1367.00 at SUPERMART was processed. Reference No:xxxxxx, Approval Code:xxxxx.';
      expect(parseCardTransactionSms(sms)).toMatchObject({
        occurredAt: '2026-11-21T18:13:28+05:00',
        amountMinor: 136700,
        merchant: 'SUPERMART',
      });
    });

    it('keeps multi-word merchants, even ones containing "was"', () => {
      const sms = SAMPLE.replace('STOCKMAN', 'WAS MART MALE');
      expect(parseCardTransactionSms(sms)?.merchant).toBe('WAS MART MALE');
    });

    it('tolerates a line break between the two sentences', () => {
      const sms = SAMPLE.replace('processed. Reference', 'processed.\nReference');
      expect(parseCardTransactionSms(sms)?.referenceNo).toBe('xxxx');
    });

    it('leaves outcomes other than "processed" unrecognized', () => {
      expect(parseCardTransactionSms(SAMPLE.replace('processed', 'declined'))).toBeNull();
    });

    it('rejects a blank merchant', () => {
      expect(parseCardTransactionSms(SAMPLE.replace('STOCKMAN', '   '))).toBeNull();
    });
  });

  describe('MIB', () => {
    const SAMPLE =
      'Your POS PURCHASE from ***7959 for 245.00 MVR at EYDIA, MV on 17.08.26 11:57 was processed successfully. Approval Code: xxx';

    it('parses the real sample message', () => {
      expect(parseCardTransactionSms(SAMPLE)).toEqual({
        bank: 'MIB',
        cardLast4: '7959',
        occurredAt: '2026-08-17T11:57:00+05:00',
        currency: 'MVR',
        amountMinor: 24500,
        merchant: 'EYDIA',
        merchantCountry: 'MV',
        approvalCode: 'xxx',
      });
    });

    it('parses a real message with an ungrouped four-digit amount and a numbered merchant', () => {
      const sms =
        'Your POS PURCHASE from ***7959 for 1476.01 MVR at ADK PHARMACY 19, MV on 13.08.25 10:23 was processed successfully. Approval Code: xxxx';
      expect(parseCardTransactionSms(sms)).toMatchObject({
        occurredAt: '2025-08-13T10:23:00+05:00',
        amountMinor: 147601,
        merchant: 'ADK PHARMACY 19',
        merchantCountry: 'MV',
      });
    });

    it('splits only the trailing country code off merchants that contain commas', () => {
      const sms = SAMPLE.replace('EYDIA, MV', 'FOO, BAR PVT LTD, MV');
      expect(parseCardTransactionSms(sms)).toMatchObject({
        merchant: 'FOO, BAR PVT LTD',
        merchantCountry: 'MV',
      });
    });

    it('splits the country code off a space-padded merchant field', () => {
      const sms = SAMPLE.replace('EYDIA, MV on', 'EYDIA, MV       on');
      expect(parseCardTransactionSms(sms)).toMatchObject({ merchant: 'EYDIA', merchantCountry: 'MV' });
    });

    it('accepts merchants without a country code', () => {
      const parsed = parseCardTransactionSms(SAMPLE.replace('EYDIA, MV', 'EYDIA'));
      expect(parsed?.merchant).toBe('EYDIA');
      expect(parsed?.merchantCountry).toBeUndefined();
    });

    it('accepts a trailing period after the approval code', () => {
      expect(parseCardTransactionSms(`${SAMPLE}.`)?.approvalCode).toBe('xxx');
    });

    it('leaves transaction types other than POS PURCHASE unrecognized', () => {
      expect(parseCardTransactionSms(SAMPLE.replace('POS PURCHASE', 'REFUND'))).toBeNull();
      expect(parseCardTransactionSms(SAMPLE.replace('POS PURCHASE', 'ATM WITHDRAWAL'))).toBeNull();
    });
  });

  describe('amounts', () => {
    const bmlWithAmount = (amount: string) =>
      `Transaction from 2207 on 21/11/26 at 19:00:21 for MVR${amount} at STOCKMAN was processed. Reference No:xxxx, Approval Code:xxx.`;
    const mibWithAmount = (amount: string) =>
      `Your POS PURCHASE from ***7959 for ${amount} MVR at EYDIA, MV on 17.08.26 11:57 was processed successfully. Approval Code: xxx`;

    it.each([
      ['999.99', 99999],
      ['1000.00', 100000],
      ['1,000.00', 100000],
      ['1,234,567.89', 123456789],
    ])('parses %s without float rounding', (amount, minorUnits) => {
      expect(parseCardTransactionSms(bmlWithAmount(amount))?.amountMinor).toBe(minorUnits);
      expect(parseCardTransactionSms(mibWithAmount(amount))?.amountMinor).toBe(minorUnits);
    });

    it.each(['1234,567.89', '1,23.45', '300', '300.0'])('rejects malformed amount %s', (amount) => {
      expect(parseCardTransactionSms(bmlWithAmount(amount))).toBeNull();
    });

    it('rejects amounts too large to count exactly', () => {
      expect(parseCardTransactionSms(bmlWithAmount('99999999999999999.00'))).toBeNull();
    });
  });

  describe('timestamps', () => {
    const bmlAt = (date: string, time: string) =>
      `Transaction from 2207 on ${date} at ${time} for MVR300.00 at STOCKMAN was processed. Reference No:xxxx, Approval Code:xxx.`;

    it('accepts a leap day', () => {
      expect(parseCardTransactionSms(bmlAt('29/02/28', '10:00:00'))?.occurredAt).toBe(
        '2028-02-29T10:00:00+05:00',
      );
    });

    it.each([
      ['29/02/26', '10:00:00'],
      ['31/04/26', '10:00:00'],
      ['00/01/26', '10:00:00'],
      ['21/13/26', '10:00:00'],
      ['21/11/26', '24:00:00'],
      ['21/11/26', '12:60:00'],
    ])('rejects impossible date %s %s', (date, time) => {
      expect(parseCardTransactionSms(bmlAt(date, time))).toBeNull();
    });
  });

  it('returns null for messages in other formats', () => {
    expect(parseCardTransactionSms('Your OTP is 123456')).toBeNull();
  });
});
