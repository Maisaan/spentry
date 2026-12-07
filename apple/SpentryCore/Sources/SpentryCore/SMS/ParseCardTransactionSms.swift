import Foundation

public func parseCardTransactionSms(_ body: String) -> CardTransaction? {
  let text = body.trimmingSmsWhitespace()
  return parseBmlCardTransactionSms(text) ?? parseMibCardTransactionSms(text)
}
