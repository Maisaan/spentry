import Foundation

public func parseCardTransactionSms(_ body: String) -> CardTransaction? {
  let text = body.jsTrimmed
  return parseBmlCardTransactionSms(text) ?? parseMibCardTransactionSms(text)
}
