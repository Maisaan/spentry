import Foundation

public func startHousehold(
  _ db: SQLiteConnection, name: String, myMemberId: String, isHead: Bool, myDisplayName: String
) throws {
  try db.write {
    if try householdRow(db) != nil { throw SpentryError("This phone is already in a household.") }
    try db.run(
      "INSERT INTO household (id, name, my_member_id, is_head, settings_revision) VALUES (1, ?, ?, ?, ?)",
      name,
      myMemberId,
      isHead ? 1 : 0,
      isHead ? 1 : 0
    )
    try db.run(
      """
      INSERT INTO household_members (member_id, display_name, is_head, is_active, local_revision)
             VALUES (?, ?, ?, 1, 1)
      """,
      myMemberId,
      myDisplayName.trimmingCharacters(in: .whitespacesAndNewlines),
      isHead ? 1 : 0
    )
  }
}

/// Forgets the household here; old visibility choices go too, so a later household starts private.
public func endHousehold(_ db: SQLiteConnection) throws {
  try db.write {
    try db.execute(
      """
      DELETE FROM household_entries;
      DELETE FROM household_ratios;
      DELETE FROM household_members;
      DELETE FROM household;
      UPDATE transactions SET household_visibility = NULL, household_record_name = NULL
        WHERE household_visibility IS NOT NULL OR household_record_name IS NOT NULL;
      """
    )
  }
}

public func getHousehold(_ db: SQLiteConnection) throws -> Household? {
  guard let row = try householdRow(db) else { return nil }
  let members = try db.rows(
    """
    SELECT member_id AS memberId, display_name AS displayName, is_head AS isHead, is_active AS isActive
         FROM household_members ORDER BY is_head DESC, display_name, member_id
    """
  ).map {
    HouseholdMember(
      memberId: $0.string("memberId"), displayName: $0.string("displayName"), isHead: $0.bool("isHead"),
      isActive: $0.bool("isActive")
    )
  }
  let savedRatio = try loadSavedRatio(db)
  let activeIds = members.filter(\.isActive).map(\.memberId)
  return Household(
    name: row.name,
    myMemberId: row.myMemberId,
    isHead: row.isHead,
    activatedAt: row.activatedAt,
    members: members,
    savedRatio: savedRatio,
    ratio: effectiveRatio(savedRatio, activeMemberIds: activeIds)
  )
}

public func listHouseholdEntries(_ db: SQLiteConnection, month: Month? = nil) throws -> [HouseholdEntry] {
  guard let month else { return try queryEntries(db, "e.is_deleted = 0", []) }
  return try queryEntries(db, "e.is_deleted = 0 AND e.occurred_at >= ? AND e.occurred_at < ?", [month, shiftMonth(month, 1)])
}

/// Nil when there is no active household to show the transaction to.
public func transactionHouseholdState(_ db: SQLiteConnection, _ transactionId: Int) throws -> TransactionHouseholdState? {
  guard let activatedAt = try householdRow(db)?.activatedAt else { return nil }
  guard
    let row = try db.first(
      """
      SELECT t.household_visibility AS visibility, s.received_at AS smsReceivedAt, t.household_record_name AS recordName
           FROM transactions t LEFT JOIN sms_messages s ON s.id = t.sms_id WHERE t.id = ?
      """,
      transactionId
    )
  else { return nil }
  let recordName = row.optionalString("recordName")
  let entries = try recordName.map { try queryEntries(db, "e.record_name = ? AND e.is_deleted = 0", [$0]) } ?? []
  return TransactionHouseholdState(
    isVisible: isVisibleToHousehold(
      row.optionalString("visibility").flatMap(HouseholdVisibility.init(rawValue:)),
      row.optionalString("smsReceivedAt"),
      activatedAt
    ),
    entry: entries.first
  )
}

public func setHouseholdVisibility(_ db: SQLiteConnection, _ transactionId: Int, _ isVisible: Bool) throws {
  try setHouseholdVisibility(db, [transactionId], isVisible)
}

public func setHouseholdVisibility(_ db: SQLiteConnection, _ transactionIds: [Int], _ isVisible: Bool) throws {
  try db.write {
    for transactionId in transactionIds {
      try db.run(
        "UPDATE transactions SET household_visibility = ? WHERE id = ?",
        isVisible ? "visible" : "hidden",
        transactionId
      )
    }
    try applyReconcilePlan(db, try planReconcileFromDatabase(db))
  }
}

public func setShared(_ db: SQLiteConnection, _ transactionId: Int, _ isShared: Bool) throws {
  try db.write {
    try applyReconcilePlan(db, try planReconcileFromDatabase(db))
    let household = try getHousehold(db)
    let row = try db.first(
      """
      SELECT e.*, EXISTS (SELECT 1 FROM lendings WHERE transaction_id = t.id) AS is_lent
             FROM transactions t JOIN household_entries e ON e.record_name = t.household_record_name
             WHERE t.id = ? AND e.is_deleted = 0
      """,
      transactionId
    )
    guard let household, let row else { throw SpentryError("Make this visible to the household before sharing it.") }
    if isShared && row.bool("is_lent") { throw SpentryError("Money you lent can’t also be a shared expense.") }
    let entry = try EntryRow(row)
    let split = isShared
      ? Split(ratio: household.ratio, shares: splitAmount(entry.amountMinor, household.ratio), paid: [])
      : nil
    try db.run(
      "UPDATE household_entries SET split_json = ?, local_revision = local_revision + 1 WHERE record_name = ?",
      try split.map(splitJSON),
      entry.recordName
    )
  }
}

/// Only the payer marks a share paid, so only your own entries change.
public func setSharePaid(_ db: SQLiteConnection, _ recordName: String, _ memberId: String, _ isPaid: Bool) throws {
  try db.write {
    let row = try db.first(
      "SELECT * FROM household_entries WHERE record_name = ? AND is_local = 1 AND is_deleted = 0",
      recordName
    )
    guard let row, var split = try parseSplit(row.optionalString("split_json")) else {
      throw SpentryError("That shared expense no longer exists.")
    }
    var paid = split.paid.filter { $0 != memberId }
    if isPaid { paid.append(memberId) }
    split.paid = paid.sorted()
    try db.run(
      "UPDATE household_entries SET split_json = ?, local_revision = local_revision + 1 WHERE record_name = ?",
      try splitJSON(split),
      recordName
    )
  }
}

public func saveRatio(_ db: SQLiteConnection, _ ratio: Ratio) throws {
  try db.write {
    guard let household = try getHousehold(db), household.isHead else {
      throw SpentryError("Only the head of the household can change the split.")
    }
    let activeIds = household.members.filter(\.isActive).map(\.memberId)
    if !isCompleteRatio(ratio, memberIds: activeIds) {
      throw SpentryError("The split has to cover everyone and add up to 100%.")
    }
    try replaceRatio(db, ratio)
    try db.run("UPDATE household SET settings_revision = settings_revision + 1")
  }
}

public func setMyDisplayName(_ db: SQLiteConnection, _ displayName: String) throws {
  let name = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
  if name.isEmpty { throw SpentryError("Enter a name.") }
  try db.write {
    try db.run(
      """
      UPDATE household_members SET display_name = ?, local_revision = local_revision + 1
             WHERE member_id = (SELECT my_member_id FROM household)
      """,
      name
    )
  }
}

// Reconciling turns your transactions into household entries. It only writes when something changed,
// so it can run after every write without feeding itself.
@discardableResult
func reconcileHousehold(_ db: SQLiteConnection, newRecordName: () -> String = randomRecordName) throws -> Bool {
  if try planReconcileFromDatabase(db).isEmpty { return false }
  try db.write {
    try applyReconcilePlan(db, try planReconcileFromDatabase(db), newRecordName: newRecordName)
  }
  return true
}

func collectOutgoing(_ db: SQLiteConnection) throws -> [OutgoingRecord] {
  guard let household = try householdRow(db) else { return [] }
  let entries = try db.rows(
    "SELECT * FROM household_entries WHERE is_local = 1 AND local_revision > pushed_revision ORDER BY occurred_at, record_name"
  ).map(EntryRow.init)
  var outgoing = try entries.map { row in
    OutgoingRecord(
      recordType: .Entry,
      recordName: row.recordName,
      revision: row.localRevision,
      payload: row.isDeleted ? nil : try entryPayloadJSON(row)
    )
  }

  let me = try db.first(
    """
    SELECT display_name AS displayName, local_revision AS revision FROM household_members
         WHERE member_id = ? AND local_revision > pushed_revision
    """,
    household.myMemberId
  )
  if let me {
    outgoing.append(
      OutgoingRecord(
        recordType: .Member,
        recordName: memberRecordName(household.myMemberId),
        revision: me.int("revision"),
        payload: try memberPayloadJSON(memberId: household.myMemberId, displayName: me.string("displayName"))
      )
    )
  }
  if household.isHead && household.settingsRevision > household.settingsPushedRevision {
    outgoing.append(
      OutgoingRecord(
        recordType: .Settings,
        recordName: settingsRecordName,
        revision: household.settingsRevision,
        payload: try settingsPayloadJSON(name: household.name, ratio: try loadSavedRatio(db))
      )
    )
  }
  return outgoing
}

/// Called once the sync outbox holds these records, which it then delivers on its own.
func markHandedOff(_ db: SQLiteConnection, _ records: [OutgoingRecord]) throws {
  if records.isEmpty { return }
  try db.write {
    for record in records {
      switch record.recordType {
      case .Entry:
        try db.run(
          "UPDATE household_entries SET pushed_revision = MAX(pushed_revision, ?) WHERE record_name = ?",
          record.revision,
          record.recordName
        )
      case .Member:
        try db.run(
          """
          UPDATE household_members SET pushed_revision = MAX(pushed_revision, ?)
                     WHERE member_id = (SELECT my_member_id FROM household)
          """,
          record.revision
        )
      case .Settings:
        try db.run(
          "UPDATE household SET settings_pushed_revision = MAX(settings_pushed_revision, ?)",
          record.revision
        )
      }
    }
    try db.run("DELETE FROM household_entries WHERE is_deleted = 1 AND pushed_revision >= local_revision")
  }
}

func applyInbound(_ db: SQLiteConnection, _ changes: [InboundChange], now: EpochMs = nowMs()) throws {
  if changes.isEmpty { return }
  try db.write {
    guard let household = try householdRow(db) else { return }
    for change in changes {
      switch change {
      case .roster(let members): try applyRoster(db, members)
      case .record(let record):
        switch record.recordType {
        case .Entry: try applyEntry(db, record.recordName, record.payload)
        case .Member: try applyMember(db, household.myMemberId, record.payload)
        case .Settings: try applySettings(db, record.payload)
        }
      }
    }
    try activateIfReady(db, now)
  }
}

private func applyEntry(_ db: SQLiteConnection, _ recordName: String, _ payload: String?) throws {
  let existing = try db.first("SELECT is_local AS isLocal FROM household_entries WHERE record_name = ?", recordName)
  // This phone wrote it, so its own copy is newer than anything coming back.
  if existing?.bool("isLocal") == true { return }
  guard let payload else {
    try db.run("DELETE FROM household_entries WHERE record_name = ?", recordName)
    return
  }
  let entry = try parseEntryPayload(payload)
  try db.run(
    """
    INSERT INTO household_entries (
           record_name, member_id, is_local, occurred_at, kind, currency, amount_minor, title, category,
           split_json, lent_repaid_minor
         ) VALUES (?, ?, 0, ?, ?, ?, ?, ?, ?, ?, ?)
         ON CONFLICT (record_name) DO UPDATE SET
           member_id = excluded.member_id, occurred_at = excluded.occurred_at, kind = excluded.kind,
           currency = excluded.currency, amount_minor = excluded.amount_minor, title = excluded.title,
           category = excluded.category, split_json = excluded.split_json, lent_repaid_minor = excluded.lent_repaid_minor
    """,
    recordName,
    entry.memberId,
    entry.projection.occurredAt,
    entry.projection.kind.rawValue,
    entry.projection.currency,
    entry.projection.amountMinor,
    entry.projection.title,
    entry.projection.category,
    try entry.split.map(splitJSON),
    entry.projection.lentRepaidMinor
  )
}

private func applyMember(_ db: SQLiteConnection, _ myMemberId: String, _ payload: String?) throws {
  guard let payload else { return }
  let member = try parseMemberPayload(payload)
  try db.run(
    """
    INSERT INTO household_members (member_id, display_name) VALUES (?, ?)
         ON CONFLICT (member_id) DO UPDATE SET display_name = excluded.display_name
           WHERE member_id <> ? OR local_revision <= pushed_revision
    """,
    member.memberId,
    member.displayName,
    myMemberId
  )
}

private func applySettings(_ db: SQLiteConnection, _ payload: String?) throws {
  guard let payload else { return }
  if let household = try householdRow(db), household.isHead, household.settingsRevision > household.settingsPushedRevision {
    return
  }
  let settings = try parseSettingsPayload(payload)
  try db.run("UPDATE household SET name = ?", settings.name)
  try replaceRatio(db, settings.ratio)
}

private func applyRoster(_ db: SQLiteConnection, _ members: [RosterMember]) throws {
  try db.run("UPDATE household_members SET is_active = 0")
  for member in members {
    try db.run(
      """
      INSERT INTO household_members (member_id, display_name, is_head, is_active) VALUES (?, '', ?, ?)
             ON CONFLICT (member_id) DO UPDATE SET is_head = excluded.is_head, is_active = excluded.is_active
      """,
      member.memberId,
      member.isHead ? 1 : 0,
      member.isActive ? 1 : 0
    )
  }
  // You're always in your own household, whatever an older share record says.
  try db.run("UPDATE household_members SET is_active = 1 WHERE member_id = (SELECT my_member_id FROM household)")
}

// From the moment a second person joins, new transactions are visible; everything before stays private.
private func activateIfReady(_ db: SQLiteConnection, _ now: EpochMs) throws {
  guard let household = try householdRow(db), household.activatedAt == nil else { return }
  let active = try db.first("SELECT COUNT(*) AS count FROM household_members WHERE is_active = 1")
  if (active?.int("count") ?? 0) < 2 { return }
  try db.run("UPDATE household SET activated_at = ?", utcIsoTimestamp(now))
  try db.run("UPDATE transactions SET household_visibility = 'hidden' WHERE household_visibility IS NULL")
}

// MARK: - Reconciling

struct ReconcilePlan {
  var create: [(transactionId: Int, projection: EntryProjection)] = []
  var update: [(recordName: String, projection: EntryProjection, split: Split?)] = []
  var unlink: [(transactionId: Int, recordName: String)] = []
  var tombstone: [String] = []

  var isEmpty: Bool { create.count + update.count + unlink.count + tombstone.count == 0 }
}

private func planReconcile(_ activatedAt: String?, _ candidates: [HouseholdCandidate], _ localEntries: [EntryRow]) throws
  -> ReconcilePlan
{
  var plan = ReconcilePlan()
  let liveEntries = localEntries.filter { !$0.isDeleted }
  let liveEntryByName = Dictionary(uniqueKeysWithValues: liveEntries.map { ($0.recordName, $0) })
  var linked = Set<String>()

  for candidate in candidates {
    let transaction = candidate.transaction
    let entry = transaction.householdRecordName.flatMap { liveEntryByName[$0] }
    let isEligible =
      if let activatedAt {
        !transaction.isSelfTransfer && isVisibleToHousehold(transaction.householdVisibility, candidate.smsReceivedAt, activatedAt)
      } else {
        false
      }

    if !isEligible {
      if let recordName = transaction.householdRecordName {
        plan.unlink.append((transaction.id, recordName))
      }
      continue
    }
    let projection = projectEntry(transaction)
    guard let entry else {
      plan.create.append((transaction.id, projection))
      continue
    }
    linked.insert(entry.recordName)
    let currentSplit = try parseSplit(entry.splitJson)
    let split = adjustSplit(currentSplit, transaction)
    if entry.projection != projection || split != currentSplit {
      plan.update.append((entry.recordName, projection, split))
    }
  }
  for entry in liveEntries where !linked.contains(entry.recordName) { plan.tombstone.append(entry.recordName) }
  return plan
}

private func planReconcileFromDatabase(_ db: SQLiteConnection) throws -> ReconcilePlan {
  guard let household = try householdRow(db) else { return ReconcilePlan() }
  let candidates = try listHouseholdCandidates(db)
  let localEntries = try db.rows("SELECT * FROM household_entries WHERE is_local = 1").map(EntryRow.init)
  return try planReconcile(household.activatedAt, candidates, localEntries)
}

private func applyReconcilePlan(
  _ db: SQLiteConnection, _ plan: ReconcilePlan, newRecordName: () -> String = randomRecordName
) throws {
  if plan.isEmpty { return }
  guard let household = try householdRow(db) else { return }
  var tombstone = plan.tombstone
  for (transactionId, recordName) in plan.unlink {
    try db.run("UPDATE transactions SET household_record_name = NULL WHERE id = ?", transactionId)
    if !tombstone.contains(recordName) { tombstone.append(recordName) }
  }
  for recordName in tombstone {
    try db.run(
      "DELETE FROM household_entries WHERE record_name = ? AND is_local = 1 AND pushed_revision = 0",
      recordName
    )
    try db.run(
      """
      UPDATE household_entries SET is_deleted = 1, split_json = NULL, local_revision = local_revision + 1
             WHERE record_name = ? AND is_local = 1 AND is_deleted = 0
      """,
      recordName
    )
  }
  for (transactionId, projection) in plan.create {
    let recordName = newRecordName()
    try db.run(
      """
      INSERT INTO household_entries (
               record_name, member_id, is_local, occurred_at, kind, currency, amount_minor, title, category,
               lent_repaid_minor, local_revision
             ) VALUES (?, ?, 1, ?, ?, ?, ?, ?, ?, ?, 1)
      """,
      recordName,
      household.myMemberId,
      projection.occurredAt,
      projection.kind.rawValue,
      projection.currency,
      projection.amountMinor,
      projection.title,
      projection.category,
      projection.lentRepaidMinor
    )
    try db.run("UPDATE transactions SET household_record_name = ? WHERE id = ?", recordName, transactionId)
  }
  for (recordName, projection, split) in plan.update {
    try db.run(
      """
      UPDATE household_entries
             SET occurred_at = ?, kind = ?, currency = ?, amount_minor = ?, title = ?, category = ?, lent_repaid_minor = ?,
                 split_json = ?, local_revision = local_revision + 1
             WHERE record_name = ?
      """,
      projection.occurredAt,
      projection.kind.rawValue,
      projection.currency,
      projection.amountMinor,
      projection.title,
      projection.category,
      projection.lentRepaidMinor,
      try split.map(splitJSON),
      recordName
    )
  }
}

private func isVisibleToHousehold(_ visibility: HouseholdVisibility?, _ smsReceivedAt: String?, _ activatedAt: String) -> Bool {
  if let visibility { return visibility == .visible }
  // received_at and activated_at are both fixed-width UTC ISO text, so comparing the text compares the instants.
  return smsReceivedAt.map { $0 >= activatedAt } ?? true
}

private func projectEntry(_ transaction: StoredTransaction) -> EntryProjection {
  EntryProjection(
    occurredAt: transaction.occurredAt,
    kind: TransactionKind(transaction.kind),
    currency: transaction.currency,
    amountMinor: transaction.amountMinor,
    title: transaction.merchant,
    category: transaction.category.rawValue,
    lentRepaidMinor: transaction.lending?.repaidMinor
  )
}

// A split keeps the ratio it was made with; only its shares follow a corrected amount.
private func adjustSplit(_ split: Split?, _ transaction: StoredTransaction) -> Split? {
  guard var split, transaction.lending == nil else { return nil }
  let sharedTotal = split.shares.values.reduce(0, +)
  if sharedTotal == transaction.amountMinor { return split }
  split.shares = splitAmount(transaction.amountMinor, split.ratio)
  return split
}

// MARK: - Reading

private func householdRow(_ db: SQLiteConnection) throws -> HouseholdRow? {
  try db.first("SELECT * FROM household WHERE id = 1").map(HouseholdRow.init)
}

private func queryEntries(_ db: SQLiteConnection, _ whereClause: String, _ params: [(any SQLParam)?]) throws -> [HouseholdEntry] {
  let me = try householdRow(db)?.myMemberId
  let rows = try db.rows(
    """
    SELECT e.*, m.display_name AS member_name, t.id AS transaction_id
         FROM household_entries e
           LEFT JOIN household_members m ON m.member_id = e.member_id
           LEFT JOIN transactions t ON e.is_local = 1 AND t.household_record_name = e.record_name
         WHERE \(whereClause)
         ORDER BY e.occurred_at DESC, e.record_name
    """,
    params
  )
  return try rows.map { row in
    let entry = try EntryRow(row)
    let memberName = row.optionalString("member_name") ?? ""
    return HouseholdEntry(
      recordName: entry.recordName,
      transactionId: row.optionalInt("transaction_id"),
      memberId: entry.memberId,
      memberName: memberName.isEmpty ? "Member" : memberName,
      isMine: entry.memberId == me,
      occurredAt: entry.occurredAt,
      kind: entry.kind,
      currency: entry.currency,
      amountMinor: entry.amountMinor,
      title: entry.title,
      category: entry.category,
      split: try parseSplit(entry.splitJson),
      lentRepaidMinor: entry.lentRepaidMinor
    )
  }
}

private func loadSavedRatio(_ db: SQLiteConnection) throws -> Ratio {
  let rows = try db.rows(
    "SELECT member_id AS memberId, basis_points AS basisPoints FROM household_ratios ORDER BY member_id"
  )
  return Dictionary(rows.map { ($0.string("memberId"), $0.int("basisPoints")) }, uniquingKeysWith: { _, last in last })
}

private func replaceRatio(_ db: SQLiteConnection, _ ratio: Ratio) throws {
  try db.run("DELETE FROM household_ratios")
  for (memberId, basisPoints) in ratio {
    try db.run("INSERT INTO household_ratios (member_id, basis_points) VALUES (?, ?)", memberId, basisPoints)
  }
}

private func memberRecordName(_ memberId: String) -> String {
  "Member-\(memberId)"
}

@usableFromInline func randomRecordName() -> String {
  let random = (0..<4).map { _ in String(format: "%08x", UInt32.random(in: .min ... .max)) }
  return "Entry-\(random.joined())"
}
