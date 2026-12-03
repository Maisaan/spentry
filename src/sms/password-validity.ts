import { toMaldivesIsoTime } from './card-transaction';

const PASSWORD_LIFETIME_MS = 2 * 60_000;
const PASSWORD_EXPIRY = /expire after (?:use or after )?(\d{2})\/(\d{2})\/20(\d{2}) (\d{2}:\d{2}:\d{2}) MVT/;

export type PasswordValidity = { issuedAt: Date; expiresAt: Date };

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
