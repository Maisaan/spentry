import Foundation

public struct SmsPurchase: Equatable, Sendable, Decodable {
  /// `password` means the purchase SMS never came and the purchase was logged from its payment password.
  public enum LoggedBy: String, Equatable, Sendable, Decodable {
    case automation, pasted, password
  }

  public var merchant: String
  public var occurredAt: String
  public var receivedAt: String
  public var loggedBy: LoggedBy

  public init(merchant: String, occurredAt: String, receivedAt: String, loggedBy: LoggedBy) {
    self.merchant = merchant
    self.occurredAt = occurredAt
    self.receivedAt = receivedAt
    self.loggedBy = loggedBy
  }
}

public func listSmsPurchasesSince(_ db: SQLiteConnection, _ since: EpochMs) throws -> [SmsPurchase] {
  try db.rows(
    SmsPurchase.self,
    """
    SELECT COALESCE(p.display_name, t.merchant) AS merchant, t.occurred_at AS occurredAt, s.received_at AS receivedAt,
                CASE WHEN s.was_pasted THEN 'pasted' WHEN t.approval_code IS NULL THEN 'password' ELSE 'automation' END
                  AS loggedBy
         FROM transactions t
         JOIN sms_messages s ON s.id = t.sms_id
         LEFT JOIN merchant_profiles p ON p.merchant_in_sms = t.merchant
         WHERE t.kind = 'card' AND julianday(t.occurred_at) >= julianday(?)
         ORDER BY julianday(t.occurred_at) DESC, t.id DESC
    """,
    try jsToISOString(since)
  )
}
