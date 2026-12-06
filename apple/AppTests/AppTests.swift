import Foundation
import Observation
import SpentryCore
import Testing

@testable import spentry

private let cardPurchaseSms =
  "Transaction from 1234 on 05/12/26 at 10:15:00 for MVR120.00 at CAFE was processed. Reference No:123456, Approval Code:654321."

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct LogBankSmsIntentTests {
  @Test func performSavesTheSmsToTheInboxRecordsACompletedRunAndStartsADrain() async throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    var drainsStarted = 0
    let capture = BankSmsCapture(applicationSupportDirectory: directory) { drainsStarted += 1 }
    let intent = LogBankSmsIntent()
    intent.message = "  \(cardPurchaseSms)\n"

    try await BankSmsCapture.$override.withValue(capture) {
      _ = try await intent.perform()
    }

    let entries = try BankSmsInboxStore(applicationSupportDirectory: directory).entries()
    #expect(entries.map(\.message) == ["  \(cardPurchaseSms)\n"])
    let runs = try CaptureRunLog(applicationSupportDirectory: directory).runs()
    #expect(runs.count == 1)
    #expect(runs.first?.outcome == .completed)
    #expect(runs.first?.inboxReceivedAt == entries.first?.receivedAt)
    #expect(runs.first?.messageLength == cardPurchaseSms.count)
    #expect(runs.first?.failure == nil)
    #expect(drainsStarted == 1)
  }

  @Test func performRecordsAFailedRunAndRethrowsWhenTheInboxCantBeWritten() async throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    // A file where the inbox folder belongs makes every inbox write fail.
    try Data().write(to: directory.appendingPathComponent("BankSmsInbox"))
    var drainsStarted = 0
    let capture = BankSmsCapture(applicationSupportDirectory: directory) { drainsStarted += 1 }
    let intent = LogBankSmsIntent()
    intent.message = cardPurchaseSms

    await #expect(throws: (any Error).self) {
      try await BankSmsCapture.$override.withValue(capture) {
        _ = try await intent.perform()
      }
    }

    let runs = try CaptureRunLog(applicationSupportDirectory: directory).runs()
    #expect(runs.map(\.outcome) == [.failed])
    #expect(runs.first?.failure != nil)
    #expect(runs.first?.inboxReceivedAt == nil)
    #expect(drainsStarted == 0)
  }
}

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct StartupTests {
  @Test func opensAnExpoEraDatabaseCopyAndSnapshotsItBeforeTheFirstNativeWrite() async throws {
    let expoData = try makeTemporaryDirectory()
    let copy = try makeTemporaryDirectory()
    defer {
      try? FileManager.default.removeItem(at: expoData)
      try? FileManager.default.removeItem(at: copy)
    }
    let expoDatabase = try openAppDatabase(in: expoData)
    try ingestSms(expoDatabase, cardPurchaseSms, 1_764_929_700_000)
    try snapshotDatabase(expoDatabase, name: databaseFileName, in: copy)
    expoDatabase.close()
    #expect(!FileManager.default.fileExists(atPath: copy.appendingPathComponent(preNativeSnapshotName).path))

    let services = AppServices(directories: try temporaryAppDirectories(database: copy))
    await services.openDatabase().value

    let session = try #require(services.session)
    let userVersion = try await session.database.run { try $0.first("PRAGMA user_version")?.int("user_version") }
    #expect(userVersion == migrations.count)
    let bodies = try await session.database.run { try $0.rows("SELECT body FROM sms_messages").map { $0.string("body") } }
    #expect(bodies == [cardPurchaseSms])
    let snapshot = try SQLiteConnection(path: copy.appendingPathComponent(preNativeSnapshotName).path)
    defer { snapshot.close() }
    #expect(try snapshot.first("SELECT COUNT(*) AS count FROM sms_messages")?.int("count") == 1)
  }

  @Test func showsTheFailureAndOpensOnRetryWithoutDeletingAnything() async throws {
    let parent = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: parent) }
    let databaseFolder = parent.appendingPathComponent("SQLite")
    try Data("not a folder".utf8).write(to: databaseFolder)

    let services = AppServices(directories: try temporaryAppDirectories(database: databaseFolder))
    await services.openDatabase().value

    guard case .failed(let message) = services.startup else {
      Issue.record("Expected a start failure, got \(services.startup)")
      return
    }
    #expect(!message.isEmpty)
    #expect(try Data(contentsOf: databaseFolder) == Data("not a folder".utf8))

    try FileManager.default.removeItem(at: databaseFolder)
    await services.openDatabase().value
    #expect(services.session != nil)
  }
}

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct DatabaseQueryTests {
  @Test func reloadsAfterEveryFinishedWrite() async throws {
    let database = try makeMigratedDatabase()
    let query = DatabaseQuery { try listUnrecognizedSms($0).count }
    let observing = Task { await query.observe(database) }
    defer { observing.cancel() }

    await waitUntil { query.value == 0 }
    try await database.run { _ = try ingestSms($0, "Not a bank format", 1_764_929_700_000) }
    await waitUntil { query.value == 1 }
  }

  @Test func reportsAFailedReadAsAnError() async throws {
    let database = Database(connection: try SQLiteConnection.inMemory())
    let query = DatabaseQuery { try listUnrecognizedSms($0).count }
    let observing = Task { await query.observe(database) }
    defer { observing.cancel() }

    await waitUntil {
      if case .error = query.state { true } else { false }
    }
  }
}

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct InboxDrainerTests {
  @Test func movesInboxSmsIntoTheDatabase() async throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let inbox = BankSmsInboxStore(applicationSupportDirectory: directory)
    try inbox.append(message: cardPurchaseSms)
    let database = try makeMigratedDatabase()
    let drainer = InboxDrainer(database: database, inbox: inbox, replies: TransferReplyStore(appGroupContainer: directory))

    await drainer.drain().value

    #expect(try inbox.entries().isEmpty)
    #expect(drainer.problem == nil)
    let count = try await database.run { try $0.first("SELECT COUNT(*) AS count FROM sms_messages")?.int("count") }
    #expect(count == 1)
  }

  @Test func leavesRepliesAloneWhileAnSmsCantBeSaved() async throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let inbox = BankSmsInboxStore(applicationSupportDirectory: directory)
    try inbox.append(message: cardPurchaseSms)
    let replies = TransferReplyStore(appGroupContainer: directory)
    try replies.append(TransferReplyEntry(smsMessage: "BML", action: .dismiss, text: nil))
    let unmigrated = Database(connection: try SQLiteConnection.inMemory())
    let drainer = InboxDrainer(database: unmigrated, inbox: inbox, replies: replies)

    await drainer.drain().value

    #expect(drainer.problem?.hasPrefix("1 bank SMS couldn't be saved yet: ") == true)
    #expect(try inbox.entries().count == 1)
    #expect(try replies.entries().count == 1)
  }

  @Test func reportsAnUnreadableReplyFolder() async throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let drainer = InboxDrainer(
      database: try makeMigratedDatabase(),
      inbox: BankSmsInboxStore(applicationSupportDirectory: directory),
      replies: TransferReplyStore(appGroupContainer: nil)
    )

    await drainer.drain().value

    #expect(drainer.problem?.hasPrefix("Couldn't read incoming bank SMS: ") == true)
  }
}

@MainActor
@Suite struct NavigationTests {
  @Test(arguments: [
    ("spentry://", DeepLinkDestination.home),
    ("spentry://review", .route(.review)),
    ("spentry:///capture-log", .route(.captureLog)),
    ("com.maisaan.spentry://settings", .route(.settings)),
    ("spentry://category/food?month=2026-11&source=BML", .route(.category(id: "food", month: "2026-11", source: "BML"))),
    ("spentry://category/food", .route(.category(id: "food", month: nil, source: nil))),
    ("spentry://transaction/12", .sheet(.transaction(id: 12))),
    ("spentry://choose-category?transactionId=7", .sheet(.chooseCategory(transactionId: 7))),
    ("spentry://add-repayment?lendingId=3", .sheet(.addRepayment(lendingId: 3))),
    ("spentry://add", .sheet(.add(slip: nil))),
    ("spentry://household-ratio", .sheet(.householdRatio)),
  ])
  func mapsLinksToScreens(link: String, destination: DeepLinkDestination) throws {
    #expect(deepLinkDestination(try #require(URL(string: link))) == destination)
  }

  @Test(arguments: ["spentry://nowhere", "spentry://transaction/abc", "https://review", "spentry://choose-category"])
  func ignoresLinksToNoScreen(link: String) throws {
    #expect(deepLinkDestination(try #require(URL(string: link))) == nil)
  }

  @Test func backClosesTheTopSheetBeforePoppingAScreen() {
    let router = Router()
    router.push(.review)
    router.present(.transaction(id: 1))
    router.present(.chooseCategory(transactionId: 1))

    router.back()
    #expect(router.sheets == [.transaction(id: 1)])
    router.back()
    #expect(router.sheets.isEmpty)
    #expect(router.path == [.review])
    router.back()
    #expect(router.path.isEmpty)
  }

  @Test func dismissingASheetAlsoClosesTheOnesAboveIt() {
    let router = Router()
    router.present(.transaction(id: 1))
    router.present(.chooseCategory(transactionId: 1))

    router.sheetBinding(at: 0).wrappedValue = nil

    #expect(router.sheets.isEmpty)
  }
}

private func makeTemporaryDirectory() throws -> URL {
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent("AppTests-\(UUID().uuidString)", isDirectory: true)
  try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  return directory
}

private func temporaryAppDirectories(database: URL) throws -> AppDirectories {
  let other = try makeTemporaryDirectory()
  return AppDirectories(database: database, applicationSupport: other, appGroupContainer: other)
}

private func makeMigratedDatabase() throws -> Database {
  let connection = try SQLiteConnection.inMemory()
  try migrateDatabase(connection)
  return Database(connection: connection)
}

/// Waits for an observable condition without polling: it rechecks each time something it reads changes.
@MainActor
private func waitUntil(_ condition: @escaping @MainActor () -> Bool) async {
  while !condition() {
    await withCheckedContinuation { continuation in
      withObservationTracking {
        _ = condition()
      } onChange: {
        continuation.resume()
      }
    }
  }
}
