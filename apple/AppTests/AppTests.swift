import Foundation
import Observation
@testable import SpentryCore
import SwiftUI
import Synchronization
import Testing
import UIKit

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
  @Test func movesTheEarlierBuildsDatabaseFolderIntoPlaceAndOpensIt() async throws {
    let parent = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: parent) }
    let legacyFolder = parent.appendingPathComponent("Documents/SQLite")
    let earlierDatabase = try openAppDatabase(in: legacyFolder)
    try ingestSms(earlierDatabase, cardPurchaseSms, 1_764_929_700_000)
    earlierDatabase.close()
    try Data("snapshot".utf8).write(to: legacyFolder.appendingPathComponent("spentry-before-native.db"))
    var directories = try temporaryAppDirectories(database: parent.appendingPathComponent("Application Support/Database"))
    directories.legacyDatabase = legacyFolder

    let services = AppServices(directories: directories, householdCloud: OfflineCloud())
    await services.openDatabase().value

    let session = try #require(services.session)
    let userVersion = try await session.database.run { try $0.first("PRAGMA user_version")?.int("user_version") }
    #expect(userVersion == migrations.count)
    let bodies = try await session.database.run { try $0.rows("SELECT body FROM sms_messages").map { $0.string("body") } }
    #expect(bodies == [cardPurchaseSms])
    #expect(!FileManager.default.fileExists(atPath: legacyFolder.path))
    #expect(!FileManager.default.fileExists(atPath: directories.database.appendingPathComponent("spentry-before-native.db").path))
  }

  @Test func anUnreadableEarlierSettingsFileKeepsFaceIdRequired() throws {
    let parent = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: parent) }
    var directories = try temporaryAppDirectories(database: parent.appendingPathComponent("Database"))
    directories.legacyDatabase = parent.appendingPathComponent("SQLite")
    try FileManager.default.createDirectory(
      at: directories.legacyDatabase.appendingPathComponent(legacySettingsFileName), withIntermediateDirectories: true
    )

    let services = AppServices(directories: directories, householdCloud: OfflineCloud())

    #expect(services.appLock.state.isRequired)
    #expect(services.appLock.isLocked)
  }

  @Test func showsTheFailureAndOpensOnRetryWithoutDeletingAnything() async throws {
    let parent = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: parent) }
    let databaseFolder = parent.appendingPathComponent("SQLite")
    try Data("not a folder".utf8).write(to: databaseFolder)

    let services = AppServices(directories: try temporaryAppDirectories(database: databaseFolder), householdCloud: OfflineCloud())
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

  @Test func retriesAFailedOpenWhenTheIntentSavesAnSmsAndDrainsIt() async throws {
    let parent = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: parent) }
    let databaseFolder = parent.appendingPathComponent("SQLite")
    try Data("not a folder".utf8).write(to: databaseFolder)
    let services = AppServices(directories: try temporaryAppDirectories(database: databaseFolder), householdCloud: OfflineCloud())
    await services.openDatabase().value
    #expect(services.session == nil)

    try FileManager.default.removeItem(at: databaseFolder)
    try await services.capture.log(cardPurchaseSms)

    await waitUntil { services.session != nil }
    let session = try #require(services.session)
    let count = { try await session.database.run { try $0.first("SELECT COUNT(*) AS count FROM sms_messages")?.int("count") } }
    await session.inboxDrainer.drain().value
    #expect(try await count() == 1)
  }

  @Test func retriesAFailedOpenOnceProtectedDataBecomesAvailable() async throws {
    let parent = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: parent) }
    let databaseFolder = parent.appendingPathComponent("SQLite")
    try Data("not a folder".utf8).write(to: databaseFolder)
    let services = AppServices(directories: try temporaryAppDirectories(database: databaseFolder), householdCloud: OfflineCloud())
    services.start()
    await waitUntil {
      if case .failed = services.startup { true } else { false }
    }

    try FileManager.default.removeItem(at: databaseFolder)
    NotificationCenter.default.post(name: UIApplication.protectedDataDidBecomeAvailableNotification, object: nil)

    await waitUntil { services.session != nil }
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

  @Test func onlyTheNewestObserverUpdatesTheState() async throws {
    let database = try makeMigratedDatabase()
    let query = DatabaseQuery<String> { _ in "initial" }
    let replaced = Task { await query.observe(database) { _ in "replaced" } }
    defer { replaced.cancel() }
    await waitUntil { query.value == "replaced" }

    let loads = Mutex(0)
    let current = Task {
      await query.observe(database) { _ in
        let count = loads.withLock { loads in
          loads += 1
          return loads
        }
        return "current \(count)"
      }
    }
    defer { current.cancel() }
    await waitUntil { query.value == "current 1" }

    // Both observers reload after this write; only the current one may show its result.
    try await database.run { _ = try ingestSms($0, "Not a bank format", 1_764_929_700_000) }
    await waitUntil { query.value == "current 2" }
    try await database.run { _ = try ingestSms($0, "Still not a bank format", 1_764_929_700_001) }
    await waitUntil { query.value == "current 3" }
  }

  @Test func startsObservingFromAnEmptyLoadingState() async throws {
    let database = try makeMigratedDatabase()
    let query = DatabaseQuery { try listUnrecognizedSms($0).count }
    // Inside a stack, like the transaction sheet's sections: there an empty Group or EmptyView never starts its task.
    let window = try hostInWindow(
      VStack(spacing: 0) {
        Text("Above")
        EmptyWhileLoading(query: query, database: database)
      }
    )
    defer { window.isHidden = true }

    await waitUntil { query.value == 0 }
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
    try replies.append(TransferReplyEntry(smsMessage: "BML", action: .dismiss))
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
@Suite(.timeLimit(.minutes(1)))
struct HouseholdControllerTests {
  @Test func countsEveryArrivalOfAnInviteEvenTheSameOneAgain() async throws {
    let cloud = OfflineCloud(invite: HouseholdInvite(householdName: "Home", ownerName: "Aisha"))
    let controller = HouseholdController(database: try makeMigratedDatabase(), cloud: cloud)
    controller.start()
    await waitUntil { controller.inviteArrivals == 1 }

    cloud.send(.inviteReceived)
    await waitUntil { controller.inviteArrivals == 2 }
    cloud.send(.inviteReceived)
    await waitUntil { controller.inviteArrivals == 3 }
    #expect(controller.invite == HouseholdInvite(householdName: "Home", ownerName: "Aisha"))
  }
}

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct ConversionSettingsTests {
  @Test func readsAgainOnceProtectedDataBecomesAvailable() async throws {
    let folder = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = SettingsStore(fileURL: folder.appendingPathComponent(SettingsStore.fileName))
    // A folder where the file belongs stands in for a file that can't be read before the first unlock.
    try FileManager.default.createDirectory(at: store.fileURL, withIntermediateDirectories: true)
    let settings = ConversionSettings(store: store)
    #expect(settings.rates == [:])

    try FileManager.default.removeItem(at: store.fileURL)
    try store.update {
      $0.convertsUsd = true
      $0.usdRate = 15.42
    }
    NotificationCenter.default.post(name: UIApplication.protectedDataDidBecomeAvailableNotification, object: nil)

    await waitUntil { settings.rates == ["USD": 15.42] }
  }
}

@Suite struct AppActivityTests {
  @Test(arguments: [
    (UIApplication.willResignActiveNotification, UIApplication.State.active, AppActivity.inactive),
    (UIApplication.didEnterBackgroundNotification, .background, .background),
    (UIApplication.willEnterForegroundNotification, .background, .background),
    (UIApplication.didBecomeActiveNotification, .active, .active),
    (UIApplication.didBecomeActiveNotification, .inactive, .inactive),
  ])
  func reportsTheActivityEachNotificationMeans(
    notification: Notification.Name, applicationState: UIApplication.State, activity: AppActivity
  ) {
    #expect(appActivity(after: notification, applicationState: applicationState) == activity)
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
  return AppDirectories(
    database: database, legacyDatabase: other.appendingPathComponent("Documents/SQLite"), applicationSupport: other,
    appGroupContainer: other
  )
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

/// A household cloud that never reaches iCloud: no household, and an optional invite that `send(.inviteReceived)` announces.
private final class OfflineCloud: HouseholdCloud {
  private let invite: HouseholdInvite?
  private let listeners = Mutex<[AsyncStream<HouseholdCloudEvent>.Continuation]>([])

  init(invite: HouseholdInvite? = nil) {
    self.invite = invite
  }

  func send(_ event: HouseholdCloudEvent) {
    for listener in listeners.withLock({ $0 }) { listener.yield(event) }
  }

  func state() async throws -> HouseholdCloudState? { nil }
  func enqueue(_ records: [OutgoingRecord]) async throws {}
  func inbox() async throws -> [CloudInboxEntry] { [] }
  func removeInboxEntries(_ ids: [String]) async throws {}
  func accountStatus() async throws -> CloudAccountStatus { .noAccount }
  func createHousehold(name: String) async throws -> CreatedHousehold { throw SpentryError("Offline") }
  func presentSharing() async throws { throw SpentryError("Offline") }
  func pendingInvite() async throws -> HouseholdInvite? { invite }
  func acceptPendingInvite() async throws -> JoinedHousehold { throw SpentryError("Offline") }
  func discardPendingInvite() async throws {}
  func leaveHousehold() async throws {}
  func syncNow() async throws {}

  func events() -> AsyncStream<HouseholdCloudEvent> {
    let (events, continuation) = AsyncStream<HouseholdCloudEvent>.makeStream()
    listeners.withLock { $0.append(continuation) }
    return events
  }
}

/// Like the sheets and their sections: nothing at all on screen until the query is ready.
private struct EmptyWhileLoading: View {
  let query: DatabaseQuery<Int>
  let database: Database

  var body: some View {
    VStack(spacing: 0) {
      if let value = query.value { Text("\(value)") }
    }
    .task { await query.observe(database) }
  }
}

@MainActor
private func hostInWindow(_ view: some View) throws -> UIWindow {
  let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
  let window = UIWindow(windowScene: scene)
  window.rootViewController = UIHostingController(rootView: view)
  window.isHidden = false
  return window
}
