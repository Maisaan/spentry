import Foundation

// Scan to pay texts the same password, then the card purchase SMS within seconds.
public let scanToPayWindowMs: EpochMs = 12_000

// BML texts a one-time password for every transfer (and for logins), but never the transfer itself.
public func possibleTransferBank(_ body: String) -> Bank? {
  let possibleTransferSms = /BML Internet Banking: Your One Time Password is [0-9]{4,8}\b/.wordBoundaryKind(.simple).asciiOnlyWordCharacters()
  return body.trimmingSmsWhitespace().starts(with: possibleTransferSms) ? .BML : nil
}
