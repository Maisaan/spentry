import type { Bank } from './card-transaction';

// BML texts a one-time password for every transfer (and for logins), but never the transfer itself.
// Must match possibleTransferSms in modules/transfer-notifications/ios/PossibleTransferNotifications.swift.
const POSSIBLE_TRANSFER_SMS = /^BML Internet Banking: Your One Time Password is \d{4,8}\b/;

export function possibleTransferBank(body: string): Bank | null {
  return POSSIBLE_TRANSFER_SMS.test(body.trim()) ? 'BML' : null;
}
