import { describe, expect, it } from 'vitest';

import type { TransferSlip } from './parse-transfer-slip';
import { decodeSlipParam, encodeSlipParam } from './slip-param';

const SLIP: TransferSlip = {
  bank: 'MIB',
  occurredAt: '2026-12-04T18:08:00+05:00',
  currency: 'MVR',
  amountMinor: 100,
  recipient: 'Hussain Ali',
  references: ['1034567851'],
  isSelfTransfer: false,
  isIncoming: false,
  isSuccessful: true,
  text: 'To: Hussain Ali',
};

describe('slip param', () => {
  it('round-trips what the Add sheet needs', () => {
    expect(decodeSlipParam(encodeSlipParam(SLIP))).toEqual({
      bank: 'MIB',
      occurredAt: SLIP.occurredAt,
      currency: 'MVR',
      amountMinor: 100,
      recipient: 'Hussain Ali',
      references: ['1034567851'],
      isSelfTransfer: false,
      text: 'To: Hussain Ali',
    });
  });

  it('rejects a param that is missing fields or holds the wrong kinds of value', () => {
    const valid = JSON.parse(encodeSlipParam(SLIP));
    const broken = [
      { ...valid, occurredAt: 'yesterday' },
      { ...valid, amountMinor: 1.5 },
      { ...valid, amountMinor: 0 },
      { ...valid, recipient: undefined },
      { ...valid, references: '1034567851' },
      { ...valid, references: [42] },
    ];
    for (const draft of broken) expect(decodeSlipParam(JSON.stringify(draft))).toBeNull();
    expect(decodeSlipParam('not json')).toBeNull();
    expect(decodeSlipParam(undefined)).toBeNull();
  });
});
