import { requireNativeModule } from 'expo';

export type BankSmsInboxEntry = {
  id: string;
  message: string;
  receivedAt: number;
};

export type BankSmsInbox = {
  entries(): Promise<BankSmsInboxEntry[]>;
  removeEntry(id: string): Promise<void>;
};

// Native side: app-intents/BankSmsInbox.swift, filled by LogBankSmsIntent.
export function getNativeBankSmsInbox(): BankSmsInbox {
  return requireNativeModule<BankSmsInbox>('BankSmsInbox');
}
