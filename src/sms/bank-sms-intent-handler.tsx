import * as AppIntents from 'expo-app-intents';
import { useSQLiteContext } from 'expo-sqlite';

import { ingestSms } from '@/db/sms-store';

// Must match the dispatch name in app-intents/LogBankSmsIntent.swift.
const LOG_BANK_SMS_INTENT = 'logBankSms';

export function BankSmsIntentHandler() {
  const db = useSQLiteContext();

  AppIntents.useAppIntents(async (pendingIntents) => {
    for (const invocation of pendingIntents) {
      if (invocation.name !== LOG_BANK_SMS_INTENT) continue;
      try {
        const message = invocation.params.message;
        if (typeof message === 'string' && message.trim()) {
          await ingestSms(db, message, new Date(invocation.createdAt));
        } else {
          console.warn('Discarding Log Bank SMS run without a message', invocation.id);
        }
        await AppIntents.removePendingInvocationAsync(invocation.id);
      } catch (error) {
        console.warn('Bank SMS stays queued for the next launch', invocation.id, error);
      }
    }
  });

  return null;
}
