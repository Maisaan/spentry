import type { TransferSlip } from './parse-transfer-slip';

/** What the Add sheet needs from a pasted slip, carried as one route param. */
type SlipDraft = Pick<
  TransferSlip,
  'bank' | 'occurredAt' | 'currency' | 'amountMinor' | 'recipient' | 'references' | 'isSelfTransfer' | 'text'
>;

export function encodeSlipParam(slip: TransferSlip): string {
  const draft: SlipDraft = {
    bank: slip.bank,
    occurredAt: slip.occurredAt,
    currency: slip.currency,
    amountMinor: slip.amountMinor,
    recipient: slip.recipient,
    isSelfTransfer: slip.isSelfTransfer,
    references: slip.references,
    text: slip.text,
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
      !Number.isNaN(Date.parse(draft.occurredAt)) &&
      typeof draft.currency === 'string' &&
      typeof draft.amountMinor === 'number' &&
      Number.isSafeInteger(draft.amountMinor) &&
      draft.amountMinor > 0 &&
      (typeof draft.recipient === 'string' || draft.recipient === null) &&
      Array.isArray(draft.references) &&
      draft.references.every((reference) => typeof reference === 'string') &&
      typeof draft.isSelfTransfer === 'boolean' &&
      typeof draft.text === 'string';
    return isDraft ? (draft as SlipDraft) : null;
  } catch {
    return null;
  }
}
