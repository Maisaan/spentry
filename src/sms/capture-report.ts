import type { SmsPurchase } from '@/db/capture-store';

import type { CaptureRun } from './capture-run-log';

// A run this soon after the app's process began means iOS launched Spentry to handle the SMS.
const APP_JUST_LAUNCHED_SECONDS = 10;
// MIB states purchase times to the minute, so a purchase can read up to a minute before its SMS.
const PURCHASE_TIME_ROUNDING_MS = 60_000;

export type ReportedRun = {
  id: string;
  startedAt: number;
  problem: string | null;
  deviceWasLocked: boolean;
  wokeApp: boolean;
  purchase: { merchant: string; secondsAfterPurchase: number } | null;
};

export type MissedPurchase = {
  merchant: string;
  occurredAt: string;
  loggedBy: 'pasted' | 'password';
  /** Negative when the nearest run came before the purchase. */
  nearestRunOffsetSeconds: number;
};

export type CaptureReport = {
  loggingSince: number | null;
  totals: { runs: number; whileLocked: number; wokeApp: number; withProblem: number; missed: number };
  missed: MissedPurchase[];
  runs: ReportedRun[];
};

export function captureLogStart(runs: CaptureRun[]): Date | null {
  return runs.length > 0 ? new Date(Math.min(...runs.map((run) => run.startedAt)) - PURCHASE_TIME_ROUNDING_MS) : null;
}

export function buildCaptureReport(runs: CaptureRun[], purchases: SmsPurchase[]): CaptureReport {
  const purchaseByReceivedAt = new Map(purchases.map((purchase) => [purchase.receivedAt, purchase]));
  const reportedRuns = runs
    .map((run) => reportRun(run, purchaseByReceivedAt))
    .sort((a, b) => b.startedAt - a.startedAt);
  const logStart = captureLogStart(runs);
  const missed = purchases.flatMap((purchase): MissedPurchase[] => {
    const purchaseAt = Date.parse(purchase.occurredAt);
    if (purchase.loggedBy === 'automation' || !logStart || purchaseAt < logStart.getTime()) return [];
    return [
      {
        merchant: purchase.merchant,
        occurredAt: purchase.occurredAt,
        loggedBy: purchase.loggedBy,
        nearestRunOffsetSeconds: nearestRunOffsetSeconds(runs, purchaseAt),
      },
    ];
  });

  return {
    loggingSince: reportedRuns.at(-1)?.startedAt ?? null,
    totals: {
      runs: reportedRuns.length,
      whileLocked: reportedRuns.filter((run) => run.deviceWasLocked).length,
      wokeApp: reportedRuns.filter((run) => run.wokeApp).length,
      withProblem: reportedRuns.filter((run) => run.problem).length,
      missed: missed.length,
    },
    missed,
    runs: reportedRuns,
  };
}

function reportRun(run: CaptureRun, purchaseByReceivedAt: Map<string, SmsPurchase>): ReportedRun {
  const purchase =
    run.inboxReceivedAt === undefined
      ? undefined
      : purchaseByReceivedAt.get(new Date(run.inboxReceivedAt).toISOString());
  return {
    id: run.id,
    startedAt: run.startedAt,
    problem: problemWith(run),
    deviceWasLocked: run.deviceWasLocked,
    wokeApp: run.processAgeSeconds !== undefined && run.processAgeSeconds < APP_JUST_LAUNCHED_SECONDS,
    purchase:
      purchase?.loggedBy === 'automation'
        ? {
            merchant: purchase.merchant,
            secondsAfterPurchase: Math.round((run.startedAt - Date.parse(purchase.occurredAt)) / 1000),
          }
        : null,
  };
}

function problemWith(run: CaptureRun): string | null {
  if (run.outcome === 'failed') return `Couldn’t save the SMS: ${run.failure ?? 'unknown error'}`;
  if (run.messageLength === 0) return 'The automation passed an empty message';
  if (run.outcome === 'started') return 'Stopped before the SMS was saved';
  if (run.outcome === 'stored') return 'Saved the SMS, but was stopped before finishing';
  return null;
}

function nearestRunOffsetSeconds(runs: CaptureRun[], purchaseAt: number): number {
  const offsets = runs.map((run) => run.startedAt - purchaseAt);
  const nearest = offsets.reduce((closest, offset) => (Math.abs(offset) < Math.abs(closest) ? offset : closest));
  return Math.round(nearest / 1000);
}
