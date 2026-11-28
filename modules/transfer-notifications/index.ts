import { requireNativeModule } from 'expo';

export type TransferReplyEntry =
  | { id: string; smsMessage: string; action: 'log'; text: string }
  | { id: string; smsMessage: string; action: 'dismiss' };

export type TransferReplies = {
  entries(): Promise<TransferReplyEntry[]>;
  removeEntry(id: string): Promise<void>;
};

// Filled by TransferNotificationResponder.swift when you answer a possible-transfer notification.
export function getNativeTransferReplies(): TransferReplies {
  return requireNativeModule<TransferReplies>('TransferReplies');
}
