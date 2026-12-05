import { describe, expect, it } from 'vitest';

import { parseTransferSlip, type RecognizedLine } from './parse-transfer-slip';

const line = (text: string, left: number, top: number, width: number, height: number): RecognizedLine => ({
  text,
  left,
  top,
  width,
  height,
});

// Positions are what Apple Vision read from real slips; names and ids are made up.
const BML_HISTORY_SLIP = [
  line('Л', 0.46, 0.039, 0.077, 0.042),
  line('Transfer successful', 0.35, 0.132, 0.301, 0.017),
  line('7,000.00', 0.353, 0.193, 0.292, 0.037),
  line('MVR', 0.451, 0.234, 0.101, 0.019),
  line('Status', 0.058, 0.297, 0.099, 0.014),
  line('SUCCESS', 0.742, 0.292, 0.199, 0.017),
  line('Transaction ID', 0.061, 0.362, 0.224, 0.012),
  line('BLAZ123456789', 0.52, 0.358, 0.42, 0.017),
  line('Post date', 0.058, 0.427, 0.148, 0.014),
  line('01/12/2026', 0.706, 0.423, 0.233, 0.017),
  line('Transaction date', 0.058, 0.491, 0.264, 0.015),
  line('01/12/2026', 0.702, 0.487, 0.236, 0.017),
  line('From', 0.061, 0.557, 0.08, 0.012),
  line('7730000012101', 0.6, 0.552, 0.34, 0.017),
  line('Reference', 0.061, 0.622, 0.156, 0.013),
  line('TRF2026120116204512', 0.47, 0.618, 0.47, 0.017),
  line('Amount', 0.058, 0.687, 0.126, 0.014),
  line('MVR -7,000.00', 0.638, 0.681, 0.304, 0.025),
  line('Description', 0.061, 0.751, 0.175, 0.016),
  line('01-12-2026 16-20-45', 0.488, 0.747, 0.454, 0.019),
  line('Ahmed Ali Mohamed', 0.32, 0.772, 0.62, 0.022),
  line('7730000099876', 0.69, 0.797, 0.25, 0.02),
  line('Internet Banking', 0.607, 0.819, 0.333, 0.025),
  line('Bank of Maldives', 0.347, 0.955, 0.294, 0.016),
];

const BML_FRESH_SLIP = [
  line('Thank you. Transfer transaction is successful.', 0.156, 0.151, 0.689, 0.018),
  line('1.00', 0.421, 0.219, 0.156, 0.038),
  line('MVR', 0.451, 0.27, 0.101, 0.02),
  line('Status', 0.055, 0.352, 0.107, 0.022),
  line('SUCCESS', 0.751, 0.353, 0.189, 0.017),
  line('Message', 0.057, 0.432, 0.148, 0.023),
  line('Thank you. Transfer transaction is', 0.278, 0.414, 0.662, 0.029),
  line('successful.', 0.726, 0.447, 0.214, 0.022),
  line('Reference', 0.057, 0.512, 0.161, 0.022),
  line('TRF2026120418013377', 0.5, 0.51, 0.44, 0.022),
  line('Transaction date', 0.06, 0.577, 0.262, 0.02),
  line('04/12/2026 18:01', 0.607, 0.577, 0.333, 0.022),
  line('From', 0.055, 0.641, 0.09, 0.022),
  line('Mohamed Ibrahim', 0.55, 0.641, 0.39, 0.022),
  line('To', 0.057, 0.722, 0.041, 0.017),
  line('Aisha Rasheed', 0.59, 0.705, 0.35, 0.022),
  line('7730000123486', 0.62, 0.741, 0.317, 0.013),
  line('Amount', 0.057, 0.803, 0.129, 0.019),
  line('MVR 1.00', 0.759, 0.802, 0.181, 0.023),
  line('Bank of Maldives', 0.358, 0.946, 0.29, 0.021),
];

const mibSlip = (heroAmount: string, heroStatus: string, dateLabel: string) => [
  line('MM', 0.221, 0.156, 0.093, 0.025),
  line('H', 0.704, 0.156, 0.043, 0.025),
  line('Mohamed Ibrahim', 0.125, 0.233, 0.3, 0.016),
  line('Hussain Ali', 0.621, 0.231, 0.25, 0.019),
  line(heroAmount, 0.376, 0.322, 0.241, 0.032),
  line(heroStatus, 0.331, 0.369, 0.339, 0.019),
  line('Transaction#', 0.048, 0.442, 0.213, 0.016),
  line('1034567851', 0.75, 0.443, 0.2, 0.015),
  line('From', 0.05, 0.505, 0.087, 0.015),
  line('Mohamed Ibrahim', 0.6, 0.503, 0.35, 0.016),
  line('To', 0.048, 0.571, 0.045, 0.017),
  line('Hussain Ali', 0.75, 0.555, 0.2, 0.017),
  line('90103456789000', 0.605, 0.583, 0.344, 0.016),
  line('Bank', 0.051, 0.64, 0.083, 0.017),
  line('Maldives Islamic Bank', 0.592, 0.64, 0.363, 0.018),
  line('Transaction Type', 0.048, 0.699, 0.28, 0.024),
  line('Transaction Date', 0.048, 0.76, 0.28, 0.021),
  line('MIB Transfer', 0.747, 0.699, 0.208, 0.019),
  line('04 Dec 2026 18:08', 0.635, 0.76, 0.315, 0.019),
  line(dateLabel, 0.048, 0.821, 0.259, 0.021),
  line('04 Dec 2026', 0.736, 0.821, 0.216, 0.019),
  line('Remarks', 0.048, 0.882, 0.147, 0.022),
  line('N/A', 0.877, 0.882, 0.072, 0.019),
  line('MALDIVES ISLAMIC BANK', 0.301, 0.945, 0.472, 0.02),
];

describe('parseTransferSlip', () => {
  it('reads a BML history slip, taking the time and payee from its description', () => {
    expect(parseTransferSlip(BML_HISTORY_SLIP)).toMatchObject({
      bank: 'BML',
      occurredAt: '2026-12-01T16:20:45+05:00',
      currency: 'MVR',
      amountMinor: 700000,
      recipient: 'Ahmed Ali Mohamed',
      references: ['TRF2026120116204512', 'BLAZ123456789'],
      isIncoming: false,
      isSuccessful: true,
    });
  });

  it('reads a fresh BML slip', () => {
    expect(parseTransferSlip(BML_FRESH_SLIP)).toMatchObject({
      bank: 'BML',
      occurredAt: '2026-12-04T18:01:00+05:00',
      currency: 'MVR',
      amountMinor: 100,
      recipient: 'Aisha Rasheed',
      references: ['TRF2026120418013377'],
      isIncoming: false,
    });
  });

  it('reads fresh and history MIB slips of one transfer alike', () => {
    const expected = {
      bank: 'MIB',
      occurredAt: '2026-12-04T18:08:00+05:00',
      currency: 'MVR',
      amountMinor: 100,
      recipient: 'Hussain Ali',
      references: ['1034567851'],
      isIncoming: false,
    };
    expect(parseTransferSlip(mibSlip('MVR 1.00', 'Transfer Successful', 'Processed Date'))).toMatchObject(expected);
    expect(parseTransferSlip(mibSlip('-MVR 1.00', 'Processed', 'Post Date'))).toMatchObject(expected);
  });

  it('reads an MIB slip as MIB when the money went to a BML account', () => {
    const toBml = mibSlip('MVR 1.00', 'Transfer Successful', 'Processed Date').map((l) =>
      l.text === 'Maldives Islamic Bank' ? { ...l, text: 'Bank of Maldives' } : l,
    );
    expect(parseTransferSlip(toBml)).toMatchObject({ bank: 'MIB' });
  });

  it('flags a history slip without a minus sign as money coming in', () => {
    expect(parseTransferSlip(mibSlip('MVR 1.00', 'Processed', 'Post Date'))).toMatchObject({ isIncoming: true });
  });

  it('flags a slip whose status is not a success', () => {
    const failed = BML_FRESH_SLIP.map((l) => (l.text === 'SUCCESS' ? { ...l, text: 'FAILED' } : l));
    expect(parseTransferSlip(failed)).toMatchObject({ isSuccessful: false });
  });

  it('spots a transfer to your own account when the slip names you on both ends', () => {
    expect(parseTransferSlip(BML_FRESH_SLIP)).toMatchObject({ isSelfTransfer: false });
    const toSelf = BML_FRESH_SLIP.map((l) => (l.text === 'Aisha Rasheed' ? { ...l, text: 'MOHAMED  ibrahim' } : l));
    expect(parseTransferSlip(toSelf)).toMatchObject({ isSelfTransfer: true, recipient: 'MOHAMED  ibrahim' });
  });

  it('keeps the slip text label by label', () => {
    expect(parseTransferSlip(BML_FRESH_SLIP)?.text).toContain('To: Aisha Rasheed / 7730000123486');
  });

  it('rejects images that are not bank slips', () => {
    expect(parseTransferSlip([line('Grocery list', 0.1, 0.1, 0.3, 0.02), line('Milk 12.00', 0.1, 0.2, 0.3, 0.02)])).toBeNull();
    expect(parseTransferSlip(BML_FRESH_SLIP.filter((l) => !/MVR|Amount/.test(l.text)))).toBeNull();
  });
});
