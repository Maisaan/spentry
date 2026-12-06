import Foundation

// BML texts a one-time password for every transfer (and for logins), but never the transfer itself.
// Must match possibleTransferSms in modules/transfer-notifications/ios/PossibleTransferNotifications.swift.
private let possibleTransferSms = JSRegex.compile(
  #"^BML Internet Banking: Your One Time Password is [0-9]{4,8}"# + JSRegex.wordBoundary
)

// Scan to pay texts the same password, then the card purchase SMS within seconds.
// Must match scanToPayWindow in modules/transfer-notifications/ios/PossibleTransferNotifications.swift.
public let scanToPayWindowMs: EpochMs = 12_000

public func possibleTransferBank(_ body: String) -> Bank? {
  possibleTransferSms.matches(body.jsTrimmed) ? .BML : nil
}
