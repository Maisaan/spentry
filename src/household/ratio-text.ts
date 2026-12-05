import type { Household } from '@/db/household-store';

import { FULL_RATIO } from './split';

/** Basis points as a percentage, dropping trailing zeros: 5000 → "50", 3333 → "33.33". */
export function formatPercent(basisPoints: number): string {
  return String(Number(((basisPoints / FULL_RATIO) * 100).toFixed(2)));
}

/** A typed percentage as basis points, or null unless it's 0–100 with at most two decimals. */
export function parsePercent(text: string): number | null {
  const trimmed = text.trim().replace(/%$/, '');
  if (!/^\d{1,3}(\.\d{1,2})?$/.test(trimmed)) return null;
  const basisPoints = Math.round(Number(trimmed) * 100);
  return basisPoints <= FULL_RATIO ? basisPoints : null;
}

export function describeRatio(household: Pick<Household, 'members' | 'ratio'>): string {
  const active = household.members.filter((m) => m.isActive);
  if (active.length < 2) return 'Equal';
  return active.map((m) => formatPercent(household.ratio[m.memberId] ?? 0)).join(' / ');
}
