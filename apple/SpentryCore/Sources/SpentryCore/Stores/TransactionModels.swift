import Foundation

/// Money lent out of a transaction, and how much of it has come back so far.
public struct Lending: Equatable, Sendable, Codable {
  public var repaidMinor: Int
  public var owedMinor: Int
  public var lastRepaidAt: String?

  public init(repaidMinor: Int, owedMinor: Int, lastRepaidAt: String?) {
    self.repaidMinor = repaidMinor
    self.owedMinor = owedMinor
    self.lastRepaidAt = lastRepaidAt
  }
}

/// The `kind` a transaction row and a household entry store.
public enum TransactionKind: String, Codable, Sendable, CaseIterable {
  case card
  case transfer
  case cash

  init(_ kind: StoredTransaction.Kind) {
    switch kind {
    case .card: self = .card
    case .transfer: self = .transfer
    case .cash: self = .cash
    }
  }
}

public enum HouseholdVisibility: String, Codable, Sendable {
  case visible
  case hidden
}

/// Where the money came from: a bank account or cash.
public enum Source: String, Codable, Sendable, CaseIterable {
  case BML
  case MIB
  case Cash

  public init(_ bank: Bank) {
    self = bank == .BML ? .BML : .MIB
  }
}

public struct StoredTransaction: Equatable, Sendable, Identifiable {
  public var id: Int
  public var occurredAt: String
  public var currency: String
  public var amountMinor: Int
  /// The name to show: for cards yours if you renamed it; for transfers whoever received it, or "<bank> transfer" until named.
  public var merchant: String
  public var category: CategoryId
  public var lending: Lending?
  /// A transfer between your own accounts, which isn't spending.
  public var isSelfTransfer: Bool
  public var hasSms: Bool
  /// Nil until a household decides it; new transactions in an active household start visible.
  public var householdVisibility: HouseholdVisibility?
  /// The household entry this transaction is shown as, if any.
  public var householdRecordName: String?
  public var kind: Kind

  public enum Kind: Equatable, Sendable {
    case card(Card)
    case transfer(bank: Bank, isNamed: Bool)
    case cash
  }

  public struct Card: Equatable, Sendable {
    public var bank: Bank
    /// How the bank wrote the merchant.
    public var merchantInSms: String
    public var merchantCountry: String?
    public var referenceNo: String?
    public var cardLast4: String?
    public var approvalCode: String?

    public init(bank: Bank, merchantInSms: String, merchantCountry: String? = nil, referenceNo: String? = nil, cardLast4: String? = nil, approvalCode: String? = nil) {
      self.bank = bank
      self.merchantInSms = merchantInSms
      self.merchantCountry = merchantCountry
      self.referenceNo = referenceNo
      self.cardLast4 = cardLast4
      self.approvalCode = approvalCode
    }
  }

  public init(
    id: Int, occurredAt: String, currency: String, amountMinor: Int, merchant: String, category: CategoryId,
    lending: Lending? = nil, isSelfTransfer: Bool = false, hasSms: Bool, householdVisibility: HouseholdVisibility? = nil,
    householdRecordName: String? = nil, kind: Kind
  ) {
    self.id = id
    self.occurredAt = occurredAt
    self.currency = currency
    self.amountMinor = amountMinor
    self.merchant = merchant
    self.category = category
    self.lending = lending
    self.isSelfTransfer = isSelfTransfer
    self.hasSms = hasSms
    self.householdVisibility = householdVisibility
    self.householdRecordName = householdRecordName
    self.kind = kind
  }

  public var bank: Bank? {
    switch kind {
    case .card(let card): card.bank
    case .transfer(let bank, _): bank
    case .cash: nil
    }
  }
}

public func sourceOf(_ transaction: StoredTransaction) -> Source {
  transaction.bank.map(Source.init) ?? .Cash
}
