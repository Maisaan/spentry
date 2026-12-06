import Foundation

@dynamicMemberLookup
public struct TransactionDetail: Equatable, Sendable {
  public var transaction: StoredTransaction
  public var smsBody: String?
  public var slipText: String?

  public init(transaction: StoredTransaction, smsBody: String?, slipText: String?) {
    self.transaction = transaction
    self.smsBody = smsBody
    self.slipText = slipText
  }

  public subscript<T>(dynamicMember keyPath: KeyPath<StoredTransaction, T>) -> T {
    transaction[keyPath: keyPath]
  }
}

public struct UnrecognizedSms: Equatable, Sendable, Identifiable {
  public var id: Int
  public var body: String
  public var receivedAt: String
  public var possibleTransferBank: Bank?
  /// A card payment password whose purchase SMS hasn't arrived.
  public var cardPassword: CardPassword?

  public init(id: Int, body: String, receivedAt: String, possibleTransferBank: Bank?, cardPassword: CardPassword?) {
    self.id = id
    self.body = body
    self.receivedAt = receivedAt
    self.possibleTransferBank = possibleTransferBank
    self.cardPassword = cardPassword
  }
}

/// A possible transfer may really be a scan to pay whose purchase SMS came in too late to drop it.
public struct SmsToReview: Equatable, Sendable, Identifiable {
  public var id: Int
  public var body: String
  public var receivedAt: String
  public var possibleTransferBank: Bank?
  public var cardPassword: CardPassword?
  public var passwordIssuedAt: String?
  /// Always a card purchase.
  public var nearbyCardPurchase: StoredTransaction?

  public init(_ sms: UnrecognizedSms, passwordIssuedAt: String?, nearbyCardPurchase: StoredTransaction?) {
    id = sms.id
    body = sms.body
    receivedAt = sms.receivedAt
    possibleTransferBank = sms.possibleTransferBank
    cardPassword = sms.cardPassword
    self.passwordIssuedAt = passwordIssuedAt
    self.nearbyCardPurchase = nearbyCardPurchase
  }
}

public enum PastedSmsOutcome: String, Sendable {
  case logged
  case alreadyLogged = "already-logged"
  case unrecognized
}

public struct TransactionFilter: Equatable, Sendable {
  public var month: Month?
  public var source: Source?
  public var search: String?
  public var onlyLending: Bool?

  public init(month: Month? = nil, source: Source? = nil, search: String? = nil, onlyLending: Bool? = nil) {
    self.month = month
    self.source = source
    self.search = search
    self.onlyLending = onlyLending
  }
}

public struct OwedLending: Equatable, Sendable {
  public var count: Int
  public var owedTotals: [CurrencyTotal]

  public init(count: Int, owedTotals: [CurrencyTotal]) {
    self.count = count
    self.owedTotals = owedTotals
  }
}

public struct TransactionsOverview: Equatable, Sendable {
  public var transactions: [StoredTransaction]
  public var sources: [Source]
  public var hasAnyTransactions: Bool
  public var hasEarlierTransactions: Bool
  public var possibleTransferCount: Int
  public var missedPurchaseCount: Int
  public var unreadableSmsCount: Int
  public var owedLending: OwedLending

  public init(
    transactions: [StoredTransaction], sources: [Source], hasAnyTransactions: Bool, hasEarlierTransactions: Bool,
    possibleTransferCount: Int, missedPurchaseCount: Int, unreadableSmsCount: Int, owedLending: OwedLending
  ) {
    self.transactions = transactions
    self.sources = sources
    self.hasAnyTransactions = hasAnyTransactions
    self.hasEarlierTransactions = hasEarlierTransactions
    self.possibleTransferCount = possibleTransferCount
    self.missedPurchaseCount = missedPurchaseCount
    self.unreadableSmsCount = unreadableSmsCount
    self.owedLending = owedLending
  }
}

@dynamicMemberLookup
public struct HouseholdCandidate: Equatable, Sendable {
  public var transaction: StoredTransaction
  public var smsReceivedAt: String?

  public init(transaction: StoredTransaction, smsReceivedAt: String?) {
    self.transaction = transaction
    self.smsReceivedAt = smsReceivedAt
  }

  public subscript<T>(dynamicMember keyPath: KeyPath<StoredTransaction, T>) -> T {
    transaction[keyPath: keyPath]
  }
}

public typealias SmsParser = (String) throws -> CardTransaction?

let unrecognizedSms = """

  FROM sms_messages s
  LEFT JOIN transactions t ON t.sms_id = s.id
  WHERE t.id IS NULL
"""

let sourceExpression = "COALESCE(t.bank, 'Cash')"

let lendingJoins = """
LEFT JOIN lendings l ON l.transaction_id = t.id
  LEFT JOIN (
    SELECT lending_id, SUM(amount_minor) AS repaid_minor, MAX(repaid_at) AS last_repaid_at
    FROM lending_repayments GROUP BY lending_id
  ) r
    ON r.lending_id = t.id
"""

let owedExpression = "t.amount_minor - COALESCE(r.repaid_minor, 0)"

let transactionsWithNames = """
transactions t
  LEFT JOIN merchant_profiles p ON t.kind = 'card' AND p.merchant_in_sms = t.merchant
  \(lendingJoins)
"""

let transactionColumns = """
t.id, t.kind, t.bank, t.card_last4, t.occurred_at, t.currency, t.amount_minor,
  COALESCE(p.display_name, t.merchant) AS merchant, t.merchant AS merchant_in_sms,
  t.merchant_country, t.reference_no, t.approval_code, COALESCE(t.category, p.category) AS category,
  t.is_self_transfer, t.sms_id IS NOT NULL AS has_sms, l.transaction_id IS NOT NULL AS is_lent, COALESCE(r.repaid_minor, 0) AS lending_repaid_minor,
  r.last_repaid_at AS lending_last_repaid_at, t.household_visibility, t.household_record_name
"""

public func listTransactions(_ db: SQLiteConnection, _ filter: TransactionFilter = TransactionFilter()) throws -> [StoredTransaction] {
  var conditions: [String] = []
  var params: [(any SQLParam)?] = []
  if let month = filter.month, !month.isEmpty {
    // occurred_at is ISO text in one fixed offset, so month bounds compare as strings and use the index.
    conditions.append("t.occurred_at >= ? AND t.occurred_at < ?")
    params.append(month)
    params.append(shiftMonth(month, 1))
  }
  if let source = filter.source {
    conditions.append("\(sourceExpression) = ?")
    params.append(source.rawValue)
  }
  if let searchText = filter.search?.jsTrimmed, !searchText.isEmpty {
    let pattern = "%\(escapeLikePattern(searchText))%"
    conditions.append("(t.merchant LIKE ? ESCAPE '\\' OR p.display_name LIKE ? ESCAPE '\\')")
    params.append(pattern)
    params.append(pattern)
  }
  if filter.onlyLending == true { conditions.append("l.transaction_id IS NOT NULL") }

  let rows = try db.rows(
    """
    SELECT \(transactionColumns)
         FROM \(transactionsWithNames)
         \(conditions.isEmpty ? "" : "WHERE \(conditions.joined(separator: " AND "))")
         ORDER BY t.occurred_at DESC, t.id DESC
    """,
    params
  )
  return try rows.map(toStoredTransaction)
}

private func escapeLikePattern(_ text: String) -> String {
  var escaped = ""
  for character in text.unicodeScalars {
    if character == "\\" || character == "%" || character == "_" { escaped.unicodeScalars.append("\\") }
    escaped.unicodeScalars.append(character)
  }
  return escaped
}

/// Every transaction not hidden from the household, plus any it already shows.
public func listHouseholdCandidates(_ db: SQLiteConnection) throws -> [HouseholdCandidate] {
  let rows = try db.rows(
    """
    SELECT \(transactionColumns), s.received_at AS sms_received_at
         FROM \(transactionsWithNames) LEFT JOIN sms_messages s ON s.id = t.sms_id
         WHERE t.household_visibility IS NOT 'hidden' OR t.household_record_name IS NOT NULL
         ORDER BY t.occurred_at, t.id
    """
  )
  return try rows.map { row in
    HouseholdCandidate(transaction: try toStoredTransaction(row), smsReceivedAt: row.optionalString("sms_received_at"))
  }
}

public func getTransactionDetail(_ db: SQLiteConnection, _ transactionId: Int) throws -> TransactionDetail? {
  let row = try db.first(
    """
    SELECT \(transactionColumns), s.body AS sms_body, t.slip_text
         FROM \(transactionsWithNames) LEFT JOIN sms_messages s ON s.id = t.sms_id
         WHERE t.id = ?
    """,
    transactionId
  )
  guard let row else { return nil }
  return TransactionDetail(
    transaction: try toStoredTransaction(row), smsBody: row.optionalString("sms_body"), slipText: row.optionalString("slip_text")
  )
}

public func loadTransactionsOverview(_ db: SQLiteConnection, _ filter: TransactionFilter = TransactionFilter()) throws -> TransactionsOverview {
  let transactions = try listTransactions(db, filter)
  let sources = try db.rows("SELECT DISTINCT \(sourceExpression) AS source FROM transactions t ORDER BY t.bank IS NULL, source")
  let flags = try db.first(
    """
    SELECT EXISTS (SELECT 1 FROM transactions) AS hasAny,
                  EXISTS (SELECT 1 FROM transactions WHERE occurred_at < ?) AS hasEarlier
    """,
    filter.month ?? ""
  )
  let unrecognized = try listUnrecognizedSms(db)
  let owedByCurrency = try db.rows(
    """
    SELECT t.currency, COUNT(*) AS count, SUM(\(owedExpression)) AS amountMinor
           FROM transactions t \(lendingJoins) WHERE l.transaction_id IS NOT NULL AND \(owedExpression) > 0
           GROUP BY t.currency
    """
  )
  let possibleTransferCount = unrecognized.filter { $0.possibleTransferBank != nil }.count
  let missedPurchaseCount = unrecognized.filter { $0.cardPassword != nil }.count
  return TransactionsOverview(
    transactions: transactions,
    sources: try sources.map { row in
      let raw = row.string("source")
      guard let source = Source(rawValue: raw) else { throw SpentryError("Unknown source \(raw).") }
      return source
    },
    hasAnyTransactions: flags?.bool("hasAny") ?? false,
    hasEarlierTransactions: flags?.bool("hasEarlier") ?? false,
    possibleTransferCount: possibleTransferCount,
    missedPurchaseCount: missedPurchaseCount,
    unreadableSmsCount: unrecognized.count - possibleTransferCount - missedPurchaseCount,
    owedLending: OwedLending(
      count: owedByCurrency.reduce(0) { $0 + $1.int("count") },
      owedTotals: owedByCurrency.map { CurrencyTotal(currency: $0.string("currency"), amountMinor: $0.int("amountMinor")) }
    )
  )
}

public func listUnrecognizedSms(_ db: SQLiteConnection) throws -> [UnrecognizedSms] {
  let rows = try db.rows("SELECT s.id, s.body, s.received_at AS receivedAt \(unrecognizedSms) ORDER BY s.received_at DESC, s.id DESC")
  return rows.map { row in
    let body = row.string("body")
    return UnrecognizedSms(
      id: row.int("id"), body: body, receivedAt: row.string("receivedAt"),
      possibleTransferBank: possibleTransferBank(body), cardPassword: parseCardPasswordSms(body)
    )
  }
}

public func listSmsToReview(_ db: SQLiteConnection) throws -> [SmsToReview] {
  try listUnrecognizedSms(db).map { sms in
    if sms.possibleTransferBank == nil && sms.cardPassword == nil {
      return SmsToReview(sms, passwordIssuedAt: nil, nearbyCardPurchase: nil)
    }
    let validity = passwordValidity(sms.body, receivedAtText: sms.receivedAt)
    return SmsToReview(
      sms,
      passwordIssuedAt: try jsToISOString(validity.issuedAt),
      nearbyCardPurchase: try sms.possibleTransferBank.flatMap { bank in try findCardPurchaseWhileValid(db, bank, validity) }
    )
  }
}

private func findCardPurchaseWhileValid(_ db: SQLiteConnection, _ bank: Bank, _ validity: StoredPasswordValidity) throws -> StoredTransaction? {
  let row = try db.first(
    """
    SELECT \(transactionColumns)
         FROM \(transactionsWithNames)
         WHERE t.kind = 'card' AND t.bank = ? AND julianday(t.occurred_at) BETWEEN julianday(?) AND julianday(?)
         ORDER BY julianday(t.occurred_at), t.id
         LIMIT 1
    """,
    bank.rawValue,
    try jsToISOString(validity.issuedAt),
    try jsToISOString(validity.expiresAt)
  )
  guard let transaction = try row.map(toStoredTransaction), case .card = transaction.kind else { return nil }
  return transaction
}

/// `passwordValidity(body, new Date(receivedAt))`, with nil standing for the NaN times of an unparsable `receivedAt`.
struct StoredPasswordValidity {
  var issuedAt: EpochMs?
  var expiresAt: EpochMs?
}

func passwordValidity(_ body: String, receivedAtText: String) -> StoredPasswordValidity {
  if let receivedAt = parseInstant(receivedAtText) {
    let validity = passwordValidity(body, receivedAt: receivedAt)
    return StoredPasswordValidity(issuedAt: validity.issuedAt, expiresAt: validity.expiresAt)
  }
  // Only an expiry the SMS states gives real times then, and those don't depend on when it was received.
  let probe = passwordValidity(body, receivedAt: 0)
  guard probe == passwordValidity(body, receivedAt: 1) else { return StoredPasswordValidity(issuedAt: nil, expiresAt: nil) }
  return StoredPasswordValidity(issuedAt: probe.issuedAt, expiresAt: probe.expiresAt)
}

func toStoredTransaction(_ row: Row) throws -> StoredTransaction {
  let id = row.int("id")
  let amountMinor = row.int("amount_minor")
  let lendingRepaidMinor = row.int("lending_repaid_minor")
  let merchant = row.string("merchant")
  let householdVisibility = try row.optionalString("household_visibility").map { raw in
    guard let visibility = HouseholdVisibility(rawValue: raw) else { throw SpentryError("Transaction \(id) has an unknown household visibility.") }
    return visibility
  }
  var transaction = StoredTransaction(
    id: id,
    occurredAt: row.string("occurred_at"),
    currency: row.string("currency"),
    amountMinor: amountMinor,
    merchant: merchant,
    category: .other,
    lending: row.bool("is_lent")
      ? Lending(
        repaidMinor: lendingRepaidMinor,
        owedMinor: max(0, amountMinor - lendingRepaidMinor),
        lastRepaidAt: row.optionalString("lending_last_repaid_at")
      )
      : nil,
    isSelfTransfer: row.bool("is_self_transfer"),
    hasSms: row.bool("has_sms"),
    householdVisibility: householdVisibility,
    householdRecordName: row.optionalString("household_record_name"),
    kind: .cash
  )
  let chosenCategory = row.optionalString("category").flatMap(CategoryId.init(rawValue:))
  let kind = row.string("kind")
  if kind == "cash" {
    transaction.category = chosenCategory ?? .other
    return transaction
  }
  guard let bankText = row.optionalString("bank") else { throw SpentryError("Transaction \(id) is missing its bank.") }
  guard let bank = Bank(rawValue: bankText) else { throw SpentryError("Transaction \(id) has an unknown bank \(bankText).") }
  if kind == "transfer" {
    transaction.kind = .transfer(bank: bank, isNamed: merchant != "")
    transaction.merchant = merchant.isEmpty ? "\(bank.rawValue) transfer" : merchant
    transaction.category = chosenCategory ?? .transfers
    return transaction
  }
  let merchantInSms = row.string("merchant_in_sms")
  transaction.kind = .card(
    StoredTransaction.Card(
      bank: bank,
      merchantInSms: merchantInSms,
      merchantCountry: row.optionalString("merchant_country"),
      referenceNo: row.optionalString("reference_no"),
      cardLast4: row.optionalString("card_last4"),
      approvalCode: row.optionalString("approval_code")
    )
  )
  transaction.category = chosenCategory ?? guessCategory(merchantInSms)
  return transaction
}
