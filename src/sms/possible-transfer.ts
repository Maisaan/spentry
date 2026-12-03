import { toMaldivesIsoTime, type Bank } from './card-transaction';

// BML texts a one-time password for every transfer (and for logins), but never the transfer itself.
// Must match possibleTransferSms in modules/transfer-notifications/ios/PossibleTransferNotifications.swift.
const POSSIBLE_TRANSFER_SMS = /^BML Internet Banking: Your One Time Password is \d{4,8}\b/;

// Scan to pay texts the same password, then the card purchase SMS within seconds.
// Must match scanToPayWindow in modules/transfer-notifications/ios/PossibleTransferNotifications.swift.
export const SCAN_TO_PAY_WINDOW_MS = 12_000;

const PASSWORD_LIFETIME_MS = 2 * 60_000;
const PASSWORD_EXPIRY = /expire after use or after (\d{2})\/(\d{2})\/20(\d{2}) (\d{2}:\d{2}:\d{2}) MVT/;

export type PasswordValidity = { issuedAt: Date; expiresAt: Date };

export function possibleTransferBank(body: string): Bank | null {
  return POSSIBLE_TRANSFER_SMS.test(body.trim()) ? 'BML' : null;
}

// The SMS states when the password expires; the Shortcut's run time can lag by a minute or more.
export function passwordValidity(body: string, receivedAt: Date): PasswordValidity {
  const expiry = body.match(PASSWORD_EXPIRY);
  const expiresAtIso = expiry && toMaldivesIsoTime(expiry[3], expiry[2], expiry[1], expiry[4]);
  if (!expiresAtIso) {
    return { issuedAt: receivedAt, expiresAt: new Date(receivedAt.getTime() + PASSWORD_LIFETIME_MS) };
  }
  const expiresAt = new Date(expiresAtIso);
  return { issuedAt: new Date(expiresAt.getTime() - PASSWORD_LIFETIME_MS), expiresAt };
}
