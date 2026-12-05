import type { Split } from './split';

export type SplitEntry = { memberId: string; currency: string; split: Split | null };

/** What one other member and you owe each other in one currency, from shared expenses not yet marked paid. */
export type MemberBalance = { memberId: string; currency: string; owedToMeMinor: number; iOweMinor: number };

export function outstandingBalances(entries: readonly SplitEntry[], me: string): MemberBalance[] {
  const balances = new Map<string, MemberBalance>();
  const balanceWith = (memberId: string, currency: string) => {
    const key = `${memberId}\u0000${currency}`;
    let balance = balances.get(key);
    if (!balance) {
      balance = { memberId, currency, owedToMeMinor: 0, iOweMinor: 0 };
      balances.set(key, balance);
    }
    return balance;
  };

  for (const { memberId: payer, currency, split } of entries) {
    if (!split) continue;
    for (const [memberId, share] of Object.entries(split.shares)) {
      if (memberId === payer || share === 0 || split.paid.includes(memberId)) continue;
      if (payer === me) balanceWith(memberId, currency).owedToMeMinor += share;
      else if (memberId === me) balanceWith(payer, currency).iOweMinor += share;
    }
  }
  return [...balances.values()].filter((b) => b.owedToMeMinor !== 0 || b.iOweMinor !== 0);
}

/** How your month total moves once shared expenses count only your share of them. */
export type ShareAdjustment = { currency: string; theirShareOfMineMinor: number; myShareOfTheirsMinor: number };

export function shareAdjustments(entries: readonly SplitEntry[], me: string): ShareAdjustment[] {
  const adjustments = new Map<string, ShareAdjustment>();
  for (const { memberId: payer, currency, split } of entries) {
    if (!split) continue;
    const adjustment = adjustments.get(currency) ?? { currency, theirShareOfMineMinor: 0, myShareOfTheirsMinor: 0 };
    for (const [memberId, share] of Object.entries(split.shares)) {
      if (payer === me && memberId !== me) adjustment.theirShareOfMineMinor += share;
      if (payer !== me && memberId === me) adjustment.myShareOfTheirsMinor += share;
    }
    adjustments.set(currency, adjustment);
  }
  return [...adjustments.values()].filter((a) => a.theirShareOfMineMinor !== 0 || a.myShareOfTheirsMinor !== 0);
}
