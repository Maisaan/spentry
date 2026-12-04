import type { TransferSlip } from './parse-transfer-slip';

/** What the Add sheet needs from a pasted slip, carried as one route param. */
export type SlipDraft = Pick<
  TransferSlip,
  'bank' | 'occurredAt' | 'currency' | 'amountMinor' | 'recipient' | 'isSelfTransfer' | 'text'
> & {
  reference: string | null;
};

export function encodeSlipParam(slip: TransferSlip): string {
  const draft: SlipDraft = {
    bank: slip.bank,
    occurredAt: slip.occurredAt,
    currency: slip.currency,
    amountMinor: slip.amountMinor,
    recipient: slip.recipient,
    isSelfTransfer: slip.isSelfTransfer,
    text: slip.text,
    reference: slip.references[0] ?? null,
  };
  return JSON.stringify(draft);
}

export function decodeSlipParam(param: string | string[] | undefined): SlipDraft | null {
  if (typeof param !== 'string') return null;
  try {
    const draft: Partial<SlipDraft> = JSON.parse(param);
    const isDraft =
      (draft.bank === 'BML' || draft.bank === 'MIB') &&
      typeof draft.occurredAt === 'string' &&
      typeof draft.currency === 'string' &&
      typeof draft.amountMinor === 'number' &&
      typeof draft.isSelfTransfer === 'boolean' &&
      typeof draft.text === 'string';
    return isDraft ? (draft as SlipDraft) : null;
  } catch {
    return null;
  }
}
