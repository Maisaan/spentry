import { describe, expect, it } from 'vitest';

import type { SmsPurchase } from '@/db/capture-store';

import { buildCaptureReport, captureLogStart } from './capture-report';
import type { CaptureRun } from './capture-run-log';

const at = (time: string) => Date.parse(`2026-12-03T${time}+05:00`);

function run(time: string, overrides: Partial<CaptureRun> = {}): CaptureRun {
  return {
    id: time,
    startedAt: at(time),
    outcome: 'completed',
    messageLength: 120,
    deviceWasLocked: false,
    processAgeSeconds: 3600,
    inboxReceivedAt: at(time),
    ...overrides,
  };
}

function purchase(merchant: string, time: string, loggedBy: SmsPurchase['loggedBy'], receivedTime = time): SmsPurchase {
  return {
    merchant,
    occurredAt: `2026-12-03T${time}+05:00`,
    receivedAt: new Date(at(receivedTime)).toISOString(),
    loggedBy,
  };
}

describe('capture report', () => {
  it('is empty before the automation has run', () => {
    expect(buildCaptureReport([], [purchase('FOODCO', '11:00:00', 'pasted')])).toEqual({
      loggingSince: null,
      totals: { runs: 0, whileLocked: 0, wokeApp: 0, withProblem: 0, missed: 0 },
      missed: [],
      runs: [],
    });
    expect(captureLogStart([])).toBeNull();
  });

  it('lists runs newest first with the purchase each one saved and how late it came', () => {
    const report = buildCaptureReport(
      [run('10:00:25'), run('12:30:09', { deviceWasLocked: true, processAgeSeconds: 1.4 })],
      [purchase('STOCKMAN', '10:00:21', 'automation', '10:00:25')],
    );

    expect(report.runs).toEqual([
      { id: '12:30:09', startedAt: at('12:30:09'), problem: null, deviceWasLocked: true, wokeApp: true, purchase: null },
      {
        id: '10:00:25',
        startedAt: at('10:00:25'),
        problem: null,
        deviceWasLocked: false,
        wokeApp: false,
        purchase: { merchant: 'STOCKMAN', secondsAfterPurchase: 4 },
      },
    ]);
    expect(report.loggingSince).toBe(at('10:00:25'));
    expect(report.totals).toEqual({ runs: 2, whileLocked: 1, wokeApp: 1, withProblem: 0, missed: 0 });
  });

  it('names what went wrong with a run', () => {
    const report = buildCaptureReport(
      [
        run('10:00:00', { outcome: 'failed', failure: 'disk full', inboxReceivedAt: undefined }),
        run('10:01:00', { messageLength: 0 }),
        run('10:02:00', { outcome: 'started', inboxReceivedAt: undefined }),
        run('10:03:00', { outcome: 'stored' }),
      ],
      [],
    );

    expect(report.runs.map((reported) => reported.problem)).toEqual([
      'Saved the SMS, but was stopped before finishing',
      'Stopped before the SMS was saved',
      'The automation passed an empty message',
      'Couldn’t save the SMS: disk full',
    ]);
    expect(report.totals.withProblem).toBe(4);
  });

  it('places each missed purchase against the nearest run', () => {
    const report = buildCaptureReport(
      [run('10:00:00'), run('11:14:52'), run('15:00:00')],
      [
        purchase('FOODCO', '11:15:00', 'pasted', '18:00:00'),
        purchase('APPLE.COM/BILL', '14:00:00', 'password'),
        purchase('STOCKMAN', '10:00:00', 'automation'),
      ],
    );

    expect(report.missed).toEqual([
      { merchant: 'FOODCO', occurredAt: '2026-12-03T11:15:00+05:00', loggedBy: 'pasted', nearestRunOffsetSeconds: -8 },
      {
        merchant: 'APPLE.COM/BILL',
        occurredAt: '2026-12-03T14:00:00+05:00',
        loggedBy: 'password',
        nearestRunOffsetSeconds: 3600,
      },
    ]);
    expect(report.totals.missed).toBe(2);
  });

  it('leaves out purchases missed before the log began, allowing for times rounded to the minute', () => {
    const runs = [run('10:00:40')];
    const report = buildCaptureReport(runs, [
      purchase('ROUNDED DOWN', '10:00:00', 'pasted'),
      purchase('BEFORE THE LOG', '09:00:00', 'pasted'),
    ]);

    expect(report.missed.map((missed) => missed.merchant)).toEqual(['ROUNDED DOWN']);
    expect(captureLogStart(runs)).toEqual(new Date(at('09:59:40')));
  });
});
