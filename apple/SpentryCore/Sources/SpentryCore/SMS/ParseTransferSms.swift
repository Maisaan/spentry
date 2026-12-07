import Foundation

public func parseTransferSms(_ body: String) -> SmsTransfer? {
  parseMibTransferSms(body.trimmingSmsWhitespace())
}
