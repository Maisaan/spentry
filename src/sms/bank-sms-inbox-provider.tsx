import * as AppIntents from 'expo-app-intents';
import { useSQLiteContext } from 'expo-sqlite';
import { createContext, use, useCallback, useEffect, useRef, useState, type ReactNode } from 'react';
import { AppState } from 'react-native';

import { ingestSms } from '@/db/sms-store';
import { describeError } from '@/describe-error';
import { getNativeTransferReplies } from '@/modules/transfer-notifications';

import { getNativeBankSmsInbox } from './bank-sms-inbox';
import { drainBankSmsInbox } from './drain-bank-sms-inbox';
import { drainTransferReplies } from './drain-transfer-replies';

// Must match the dispatch name in app-intents/LogBankSmsIntent.swift.
const INBOX_CHANGED_SIGNAL = 'bankSmsInboxChanged';

const InboxProblemContext = createContext<string | null>(null);

export function useBankSmsInboxProblem(): string | null {
  return use(InboxProblemContext);
}

export function BankSmsInboxProvider({ children }: { children: ReactNode }) {
  const db = useSQLiteContext();
  const [problem, setProblem] = useState<string | null>(null);
  const drainQueue = useRef(Promise.resolve());

  const drain = useCallback(() => {
    drainQueue.current = drainQueue.current.then(async () => {
      try {
        const smsResult = await drainBankSmsInbox(getNativeBankSmsInbox(), (message, receivedAt) =>
          ingestSms(db, message, receivedAt),
        );
        if (smsResult.failedCount > 0) {
          setProblem(`${smsResult.failedCount} bank SMS couldn't be saved yet: ${describeError(smsResult.firstError)}`);
          return;
        }
        const replyResult = await drainTransferReplies(db, getNativeTransferReplies());
        if (replyResult.failedCount > 0) {
          setProblem(
            `${replyResult.failedCount} transfer replies couldn't be saved yet: ${describeError(replyResult.firstError)}`,
          );
        } else {
          setProblem(null);
        }
      } catch (error) {
        setProblem(`Couldn't read incoming bank SMS: ${describeError(error)}`);
      }
    });
    return drainQueue.current;
  }, [db]);

  AppIntents.useAppIntents(async (pendingIntents) => {
    await drain();
    for (const invocation of pendingIntents) {
      if (invocation.name === INBOX_CHANGED_SIGNAL) {
        await AppIntents.removePendingInvocationAsync(invocation.id);
      }
    }
  });

  useEffect(() => {
    const subscription = AppState.addEventListener('change', (state) => {
      if (state === 'active') drain();
    });
    return () => subscription.remove();
  }, [drain]);

  return <InboxProblemContext value={problem}>{children}</InboxProblemContext>;
}
