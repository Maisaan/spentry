import { requireNativeModule } from 'expo';

/** One run of the Log Bank SMS intent, started by the Shortcuts automation. Times are epoch milliseconds. */
export type CaptureRun = {
  id: string;
  startedAt: number;
  /** `started` and `stored` mean iOS stopped the run before it finished. */
  outcome: 'started' | 'stored' | 'completed' | 'failed';
  failure?: string;
  messageLength: number;
  deviceWasLocked: boolean;
  processAgeSeconds?: number;
  /** Matches `received_at` of the SMS this run saved. */
  inboxReceivedAt?: number;
};

type CaptureRunLog = {
  captureRuns(): Promise<CaptureRun[]>;
};

// Native side: app-intents/CaptureRunLog.swift, filled by LogBankSmsIntent.
export function listCaptureRuns(): Promise<CaptureRun[]> {
  return requireNativeModule<CaptureRunLog>('BankSmsInbox').captureRuns();
}
