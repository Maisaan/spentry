import { parseMibTransferSms } from './banks/mib';
import type { SmsTransfer } from './card-transaction';

export function parseTransferSms(body: string): SmsTransfer | null {
  return parseMibTransferSms(body.trim());
}
