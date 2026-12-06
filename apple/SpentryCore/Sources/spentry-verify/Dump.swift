import Foundation
import SpentryCore

// Keep every name, shape and order here identical to src/db/golden-dump.verify.ts: `diff` of the two outputs is the check.

let dumpSearchTerms = ["a", "mart", "cafe", "transfer", "%", "_", " stelco ", "no-such-merchant"]
private let dumpSources: [Source?] = [nil, .BML, .MIB, .Cash]
/// The rate settings stores as text; 15.42 exercises Math.round on foreign amounts.
private let dumpRateSettings: [(name: String, rates: ConversionRates)] = [("none", [:]), ("usd15.42", ["USD": 15.42])]

func goldenDump(_ db: SQLiteConnection, now: EpochMs) throws -> JSONValue {
  let today = maldivesToday(now)
  let allTransactions = try listTransactions(db)
  let months = Array(Set(allTransactions.map { monthOf($0.occurredAt) } + [monthOf(today)])).sorted(by: >)

  var overviews: [JSONValue] = []
  for month in months {
    for source in dumpSources {
      overviews.append(.object([
        "month": .string(month),
        "source": .optional(source?.rawValue),
        "overview": overviewJSON(try loadTransactionsOverview(db, TransactionFilter(month: month, source: source))),
      ]))
    }
  }

  let searches = try dumpSearchTerms.map { term in
    JSONValue.object([
      "term": .string(term),
      "overview": overviewJSON(try loadTransactionsOverview(db, TransactionFilter(search: term))),
    ])
  }

  let details = try allTransactions.map { transaction -> JSONValue in
    let detail = try getTransactionDetail(db, transaction.id)
    return .object([
      "id": .int(transaction.id),
      "detail": .optional(detail.map(detailJSON)),
      "fullDateTime": .string(fullDateTime(transaction.occurredAt)),
      "householdState": .optional(try transactionHouseholdState(db, transaction.id).map(householdStateJSON)),
      "repayments": transaction.lending == nil ? .null : .array(try listRepayments(db, transaction.id).map(repaymentJSON)),
    ])
  }

  let spending = try months.map { month -> JSONValue in
    let transactions = try loadTransactionsOverview(db, TransactionFilter(month: month)).transactions
    let monthSpending = spendingOf(transactions)
    var byRates: [String: JSONValue] = [:]
    for setting in dumpRateSettings {
      let summary = summarizeInHomeCurrency(monthSpending, rates: setting.rates)
      byRates[setting.name] = .object([
        "totalsByGroup": .array(homeCurrencyTotalsByGroup(monthSpending, rates: setting.rates).map(groupTotalJSON)),
        "summary": summaryJSON(summary),
        "totalText": .string(formatAmount(summary.totalMinor)),
        "homeCurrencyTotal": .int(homeCurrencyTotal(monthSpending, rates: setting.rates)),
      ])
    }
    let sections = groupByDay(transactions)
    return .object([
      "month": .string(month),
      "title": .string(monthTitle(month, today: today)),
      "spending": .array(monthSpending.map(spendingJSON)),
      "byRates": .object(byRates),
      "daySections": .array(sections.map(daySectionJSON)),
      "dayTitles": .array(sections.map { section in
        .object([
          "date": .string(section.date),
          "title": .string(dayTitle(section.date, today: today)),
          "totals": .array(section.totals.map { .string(formatMoney($0)) }),
        ])
      }),
    ])
  }

  let lendings = try listTransactions(db, TransactionFilter(onlyLending: true))
  let owed = lendings.filter { ($0.lending?.owedMinor ?? 0) > 0 }
  let repaid = lendings.filter { $0.lending?.owedMinor == 0 }
  var homeOwed: [String: JSONValue] = [:]
  for setting in dumpRateSettings {
    let owedAmounts = owed.map { CurrencyTotal(currency: $0.currency, amountMinor: $0.lending?.owedMinor ?? 0) }
    homeOwed[setting.name] = .int(homeCurrencyTotal(owedAmounts, rates: setting.rates))
  }

  let cashMerchants = allTransactions.reduce(into: [String]()) { merchants, transaction in
    if case .cash = transaction.kind, !merchants.contains(transaction.merchant) { merchants.append(transaction.merchant) }
  }

  let parsedSms = try db.rows("SELECT id, body, received_at AS receivedAt, was_pasted AS wasPasted FROM sms_messages ORDER BY id")
    .map(parsedSmsJSON)

  return .object([
    "now": .string(isoString(now)),
    "today": .string(today),
    "months": .array(months.map(JSONValue.string)),
    "overviews": .array(overviews),
    "searches": .array(searches),
    "details": .array(details),
    "unrecognizedSms": .array(try listUnrecognizedSms(db).map(unrecognizedJSON)),
    "smsToReview": .array(try listSmsToReview(db).map(smsToReviewJSON)),
    "parsedSms": .array(parsedSms),
    "lending": .object([
      "transactions": .array(lendings.map(transactionJSON)),
      "owedIds": .array(owed.map { .int($0.id) }),
      "repaidIds": .array(repaid.map { .int($0.id) }),
      "homeOwed": .object(homeOwed),
    ]),
    "capturePurchases": .array(try listSmsPurchasesSince(db, 0).map(smsPurchaseJSON)),
    "household": try householdJSON(db, months: months, today: today),
    "spending": .array(spending),
    "usedCurrencies": .array(try listUsedCurrencies(db).map(JSONValue.string)),
    "lastCashCategory": .array(try cashMerchants.map { merchant in
      .object(["merchant": .string(merchant), "category": .optional(try lastCashCategoryFor(db, merchant)?.rawValue)])
    }),
  ])
}

private func householdJSON(_ db: SQLiteConnection, months: [Month], today: LocalDate) throws -> JSONValue {
  let household = try getHousehold(db)
  let entries = try listHouseholdEntries(db)
  let candidates = try listHouseholdCandidates(db)
  let outgoing = try collectOutgoing(db)
  guard let household else {
    return .object([
      "household": .null,
      "entries": .array(entries.map(entryJSON)),
      "candidates": .array(candidates.map(candidateJSON)),
      "outgoing": .array(outgoing.map(outgoingJSON)),
    ])
  }
  let me = household.myMemberId
  let splitEntries = entries.map { SplitEntry(memberId: $0.memberId, currency: $0.currency, split: $0.split) }
  let byMonth = try months.map { month -> JSONValue in
    let monthEntries = try listHouseholdEntries(db, month: month)
    let monthSplitEntries = monthEntries.map { SplitEntry(memberId: $0.memberId, currency: $0.currency, split: $0.split) }
    let spending = spendingOf(try loadTransactionsOverview(db, TransactionFilter(month: month)).transactions)
    var breakdowns: [String: JSONValue] = [:]
    for setting in dumpRateSettings {
      let paidMinor = summarizeInHomeCurrency(spending, rates: setting.rates).totalMinor
      breakdowns[setting.name] = monthBreakdownJSON(
        monthBreakdown(paidMinor, monthSplitEntries, splitEntries, me: me, rates: setting.rates)
      )
    }
    return .object([
      "month": .string(month),
      "entries": .array(monthEntries.map(entryJSON)),
      "shareAdjustments": .array(shareAdjustments(monthSplitEntries, me: me).map(shareAdjustmentJSON)),
      "breakdowns": .object(breakdowns),
    ])
  }
  return .object([
    "household": householdValueJSON(household),
    "ratioText": .string(describeRatio(household)),
    "entries": .array(entries.map(entryJSON)),
    "balances": .array(outstandingBalances(splitEntries, me: me).map(balanceJSON)),
    "byMonth": .array(byMonth),
    "candidates": .array(candidates.map(candidateJSON)),
    "outgoing": .array(outgoing.map(outgoingJSON)),
  ])
}

// MARK: - Shapes, named and nested as the TS objects are

func transactionJSON(_ t: StoredTransaction) -> JSONValue {
  transactionObject(t).value
}

private func transactionObject(_ t: StoredTransaction) -> JSONObject {
  var object = JSONObject()
  object["id"] = .int(t.id)
  object["occurredAt"] = .string(t.occurredAt)
  object["currency"] = .string(t.currency)
  object["amountMinor"] = .int(t.amountMinor)
  object["merchant"] = .string(t.merchant)
  object["category"] = .string(t.category.rawValue)
  object["lending"] = t.lending.map { lending in
    .object([
      "repaidMinor": .int(lending.repaidMinor), "owedMinor": .int(lending.owedMinor),
      "lastRepaidAt": .optional(lending.lastRepaidAt),
    ])
  } ?? .null
  object["isSelfTransfer"] = .bool(t.isSelfTransfer)
  object["hasSms"] = .bool(t.hasSms)
  object["householdVisibility"] = .optional(t.householdVisibility?.rawValue)
  object["householdRecordName"] = .optional(t.householdRecordName)
  switch t.kind {
  case .cash:
    object["kind"] = .string("cash")
  case .transfer(let bank, let isNamed):
    object["kind"] = .string("transfer")
    object["bank"] = .string(bank.rawValue)
    object["isNamed"] = .bool(isNamed)
  case .card(let card):
    object["kind"] = .string("card")
    object["bank"] = .string(card.bank.rawValue)
    object["merchantInSms"] = .string(card.merchantInSms)
    object.omitIfNil("cardLast4", card.cardLast4)
    object.omitIfNil("merchantCountry", card.merchantCountry)
    object.omitIfNil("referenceNo", card.referenceNo)
    object.omitIfNil("approvalCode", card.approvalCode)
  }
  return object
}

private func detailJSON(_ detail: TransactionDetail) -> JSONValue {
  var object = transactionObject(detail.transaction)
  object["smsBody"] = .optional(detail.smsBody)
  object["slipText"] = .optional(detail.slipText)
  return object.value
}

private func candidateJSON(_ candidate: HouseholdCandidate) -> JSONValue {
  var object = transactionObject(candidate.transaction)
  object["smsReceivedAt"] = .optional(candidate.smsReceivedAt)
  return object.value
}

private func overviewJSON(_ overview: TransactionsOverview) -> JSONValue {
  .object([
    "transactions": .array(overview.transactions.map(transactionJSON)),
    "sources": .array(overview.sources.map { .string($0.rawValue) }),
    "hasAnyTransactions": .bool(overview.hasAnyTransactions),
    "hasEarlierTransactions": .bool(overview.hasEarlierTransactions),
    "possibleTransferCount": .int(overview.possibleTransferCount),
    "missedPurchaseCount": .int(overview.missedPurchaseCount),
    "unreadableSmsCount": .int(overview.unreadableSmsCount),
    "owedLending": .object([
      "count": .int(overview.owedLending.count),
      "owedTotals": .array(overview.owedLending.owedTotals.map(currencyTotalJSON)),
    ]),
  ])
}

private func currencyTotalJSON(_ total: CurrencyTotal) -> JSONValue {
  .object(["currency": .string(total.currency), "amountMinor": .int(total.amountMinor)])
}

private func cardPasswordJSON(_ password: CardPassword) -> JSONValue {
  .object(["currency": .string(password.currency), "amountMinor": .int(password.amountMinor), "merchant": .string(password.merchant)])
}

private func unrecognizedFields(id: Int, body: String, receivedAt: String, bank: Bank?, password: CardPassword?) -> [String: JSONValue] {
  [
    "id": .int(id),
    "body": .string(body),
    "receivedAt": .string(receivedAt),
    "possibleTransferBank": .optional(bank?.rawValue),
    "cardPassword": .optional(password.map(cardPasswordJSON)),
  ]
}

private func unrecognizedJSON(_ sms: UnrecognizedSms) -> JSONValue {
  .object(unrecognizedFields(id: sms.id, body: sms.body, receivedAt: sms.receivedAt, bank: sms.possibleTransferBank, password: sms.cardPassword))
}

private func smsToReviewJSON(_ sms: SmsToReview) -> JSONValue {
  var fields = unrecognizedFields(
    id: sms.id, body: sms.body, receivedAt: sms.receivedAt, bank: sms.possibleTransferBank, password: sms.cardPassword
  )
  fields["passwordIssuedAt"] = .optional(sms.passwordIssuedAt)
  fields["nearbyCardPurchase"] = .optional(sms.nearbyCardPurchase.map(transactionJSON))
  return .object(fields)
}

private func parsedSmsJSON(_ row: Row) -> JSONValue {
  let body = row.string("body")
  let receivedAt = row.string("receivedAt")
  let validity = parseInstant(receivedAt).map { passwordValidity(body, receivedAt: $0) }
  return .object([
    "id": .int(row.int("id")),
    "receivedAt": .string(receivedAt),
    "wasPasted": .bool(row.bool("wasPasted")),
    "card": .optional(parseCardTransactionSms(body).map(cardTransactionJSON)),
    "transfer": .optional(parseTransferSms(body).map(smsTransferJSON)),
    "cardPassword": .optional(parseCardPasswordSms(body).map(cardPasswordJSON)),
    "possibleTransferBank": .optional(possibleTransferBank(body)?.rawValue),
    "isIgnored": .bool(isIgnoredSms(body)),
    "passwordValidity": .optional(validity.map { validity in
      .object(["issuedAt": .string(isoString(validity.issuedAt)), "expiresAt": .string(isoString(validity.expiresAt))])
    }),
  ])
}

private func cardTransactionJSON(_ card: CardTransaction) -> JSONValue {
  var object = JSONObject()
  object["bank"] = .string(card.bank.rawValue)
  object["cardLast4"] = .string(card.cardLast4)
  object["occurredAt"] = .string(card.occurredAt)
  object["currency"] = .string(card.currency)
  object["amountMinor"] = .int(card.amountMinor)
  object["merchant"] = .string(card.merchant)
  object.omitIfNil("merchantCountry", card.merchantCountry)
  object.omitIfNil("referenceNo", card.referenceNo)
  object["approvalCode"] = .string(card.approvalCode)
  return object.value
}

private func smsTransferJSON(_ transfer: SmsTransfer) -> JSONValue {
  var object = JSONObject()
  object["bank"] = .string(transfer.bank.rawValue)
  object["occurredAt"] = .string(transfer.occurredAt)
  object["currency"] = .string(transfer.currency)
  object["amountMinor"] = .int(transfer.amountMinor)
  object.omitIfNil("referenceNo", transfer.referenceNo)
  return object.value
}

private func repaymentJSON(_ repayment: Repayment) -> JSONValue {
  .object(["id": .int(repayment.id), "repaidAt": .string(repayment.repaidAt), "amountMinor": .int(repayment.amountMinor)])
}

private func smsPurchaseJSON(_ purchase: SmsPurchase) -> JSONValue {
  .object([
    "merchant": .string(purchase.merchant), "occurredAt": .string(purchase.occurredAt),
    "receivedAt": .string(purchase.receivedAt), "loggedBy": .string(purchase.loggedBy.rawValue),
  ])
}

private func spendingJSON(_ spending: Spending) -> JSONValue {
  .object(["group": .string(spending.group.rawValue), "currency": .string(spending.currency), "amountMinor": .int(spending.amountMinor)])
}

private func groupTotalJSON(_ total: GroupTotal) -> JSONValue {
  .object(["group": .string(total.group.rawValue), "amountMinor": .int(total.amountMinor)])
}

private func summaryJSON(_ summary: HomeCurrencySummary) -> JSONValue {
  .object([
    "totalMinor": .int(summary.totalMinor),
    "convertedTotals": .array(summary.convertedTotals.map { total in
      .object(["currency": .string(total.currency), "amountMinor": .int(total.amountMinor), "homeAmountMinor": .int(total.homeAmountMinor)])
    }),
    "unconvertedTotals": .array(summary.unconvertedTotals.map(currencyTotalJSON)),
  ])
}

private func daySectionJSON(_ section: DaySection) -> JSONValue {
  .object([
    "date": .string(section.date),
    "totals": .array(section.totals.map(currencyTotalJSON)),
    "data": .array(section.data.map(transactionJSON)),
  ])
}

private func householdValueJSON(_ household: Household) -> JSONValue {
  .object([
    "name": .string(household.name),
    "myMemberId": .string(household.myMemberId),
    "isHead": .bool(household.isHead),
    "activatedAt": .optional(household.activatedAt),
    "members": .array(household.members.map { member in
      .object([
        "memberId": .string(member.memberId), "displayName": .string(member.displayName),
        "isHead": .bool(member.isHead), "isActive": .bool(member.isActive),
      ])
    }),
    "savedRatio": household.savedRatio.json,
    "ratio": household.ratio.json,
  ])
}

private func splitJSONValue(_ split: Split) -> JSONValue {
  .object(["ratio": split.ratio.json, "shares": split.shares.json, "paid": .array(split.paid.map(JSONValue.string))])
}

private func entryJSON(_ entry: HouseholdEntry) -> JSONValue {
  .object([
    "recordName": .string(entry.recordName),
    "transactionId": .optional(entry.transactionId),
    "memberId": .string(entry.memberId),
    "memberName": .string(entry.memberName),
    "isMine": .bool(entry.isMine),
    "occurredAt": .string(entry.occurredAt),
    "kind": .string(entry.kind.rawValue),
    "currency": .string(entry.currency),
    "amountMinor": .int(entry.amountMinor),
    "title": .string(entry.title),
    "category": .string(entry.category),
    "split": .optional(entry.split.map(splitJSONValue)),
    "lentRepaidMinor": .optional(entry.lentRepaidMinor),
  ])
}

private func householdStateJSON(_ state: TransactionHouseholdState) -> JSONValue {
  .object(["isVisible": .bool(state.isVisible), "entry": .optional(state.entry.map(entryJSON))])
}

private func balanceJSON(_ balance: MemberBalance) -> JSONValue {
  .object([
    "memberId": .string(balance.memberId), "currency": .string(balance.currency),
    "owedToMeMinor": .int(balance.owedToMeMinor), "iOweMinor": .int(balance.iOweMinor),
  ])
}

private func shareAdjustmentJSON(_ adjustment: ShareAdjustment) -> JSONValue {
  .object([
    "currency": .string(adjustment.currency),
    "theirShareOfMineMinor": .int(adjustment.theirShareOfMineMinor),
    "myShareOfTheirsMinor": .int(adjustment.myShareOfTheirsMinor),
  ])
}

private func monthBreakdownJSON(_ breakdown: MonthBreakdown) -> JSONValue {
  .object([
    "paidMinor": .int(breakdown.paidMinor), "myShareMinor": .int(breakdown.myShareMinor),
    "owedToMeMinor": .int(breakdown.owedToMeMinor), "iOweMinor": .int(breakdown.iOweMinor),
  ])
}

private func outgoingJSON(_ record: OutgoingRecord) -> JSONValue {
  .object([
    "recordType": .string(record.recordType.rawValue), "recordName": .string(record.recordName),
    "revision": .int(record.revision), "payload": .optional(record.payload),
  ])
}
