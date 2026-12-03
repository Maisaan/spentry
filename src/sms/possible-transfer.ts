import type { Bank } from './card-transaction';

// BML texts a one-time password for every transfer (and for logins), but never the transfer itself.
// Must match possibleTransferSms in modules/transfer-notifications/ios/PossibleTransferNotifications.swift.
const POSSIBLE_TRANSFER_SMS = /^BML Internet Banking: Your One Time Password is \d{4,8}\b/;

// Scan to pay texts the same password, then the card purchase SMS within seconds.
// Must match scanToPayWindow in modules/transfer-notifications/ios/PossibleTransferNotifications.swift.
export const SCAN_TO_PAY_WINDOW_MS = 12_000;

// A password lasts a few minutes, and Shortcuts can log texts late or out of order.
export const NEARBY_CARD_PURCHASE_WINDOW_MS = 5 * 60_000;

export function possibleTransferBank(body: string): Bank | null {
  return POSSIBLE_TRANSFER_SMS.test(body.trim()) ? 'BML' : null;
}
