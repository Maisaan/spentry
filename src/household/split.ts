export const FULL_RATIO = 10_000;

/** Basis points per member id, summing to FULL_RATIO. */
export type Ratio = Record<string, number>;
/** Minor units per member id. */
export type Shares = Record<string, number>;

export type Split = { ratio: Ratio; shares: Shares; paid: string[] };

export function isCompleteRatio(ratio: Ratio, memberIds: readonly string[]): boolean {
  const ids = Object.keys(ratio);
  return (
    ids.length === memberIds.length &&
    memberIds.every((id) => Number.isInteger(ratio[id]) && ratio[id] >= 0) &&
    ids.reduce((sum, id) => sum + ratio[id], 0) === FULL_RATIO
  );
}

export function equalRatio(memberIds: readonly string[]): Ratio {
  return distribute(FULL_RATIO, Object.fromEntries(memberIds.map((id) => [id, 1])));
}

/** The head's ratio while it covers exactly today's members, otherwise an equal split. */
export function effectiveRatio(savedRatio: Ratio, activeMemberIds: readonly string[]): Ratio {
  return isCompleteRatio(savedRatio, activeMemberIds) ? savedRatio : equalRatio(activeMemberIds);
}

export function splitAmount(amountMinor: number, ratio: Ratio): Shares {
  return distribute(amountMinor, ratio);
}

/** Largest remainder, ties to the lower member id, so every device arrives at the same shares. */
function distribute(total: number, weights: Record<string, number>): Record<string, number> {
  const ids = Object.keys(weights).sort();
  const weightSum = ids.reduce((sum, id) => sum + weights[id], 0);
  if (weightSum === 0) return Object.fromEntries(ids.map((id) => [id, 0]));

  const exact = ids.map((id) => ({ id, value: (total * weights[id]) / weightSum }));
  const result = Object.fromEntries(exact.map(({ id, value }) => [id, Math.floor(value)]));
  let left = total - ids.reduce((sum, id) => sum + result[id], 0);
  const byRemainder = [...exact].sort((a, b) => b.value - Math.floor(b.value) - (a.value - Math.floor(a.value)));
  for (const { id } of byRemainder) {
    if (left === 0) break;
    result[id] += 1;
    left -= 1;
  }
  return result;
}

export function parseSplit(json: string | null): Split | null {
  if (json === null) return null;
  const value: unknown = JSON.parse(json);
  if (!isSplit(value)) throw new Error('A shared expense has a split this version can’t read.');
  return value;
}

function isSplit(value: unknown): value is Split {
  if (typeof value !== 'object' || value === null) return false;
  const { ratio, shares, paid } = value as Record<string, unknown>;
  return isNumberRecord(ratio) && isNumberRecord(shares) && Array.isArray(paid) && paid.every((id) => typeof id === 'string');
}

function isNumberRecord(value: unknown): value is Record<string, number> {
  return (
    typeof value === 'object' &&
    value !== null &&
    Object.values(value).every((amount) => typeof amount === 'number' && Number.isInteger(amount))
  );
}
