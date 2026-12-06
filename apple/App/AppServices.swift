import Observation
import SpentryCore
import UIKit

/// Where the app keeps its data; tests point these at temporary folders.
struct AppDirectories: Sendable {
  /// `Documents/SQLite`, where expo-sqlite kept `spentry.db` and the kv-store file.
  var database: URL
  var applicationSupport: URL
  var appGroupContainer: URL?

  static var live: AppDirectories {
    AppDirectories(
      database: URL.documentsDirectory.appending(path: "SQLite", directoryHint: .isDirectory),
      applicationSupport: .applicationSupportDirectory,
      appGroupContainer: FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: TransferReplyStore.appGroup)
    )
  }
}

/// The composition root. Made by the first of the app delegate or the intent to ask, since iOS can launch the app
/// in the background just to run the intent, with no scene.
@Observable
@MainActor
final class AppServices {
  enum Startup {
    case opening
    case failed(message: String)
    case ready(AppSession)
  }

  static let shared = AppServices(directories: .live)

  private(set) var startup: Startup = .opening

  @ObservationIgnored let directories: AppDirectories
  @ObservationIgnored let keyValueStore: KeyValueStore
  @ObservationIgnored let appLock: AppLock
  @ObservationIgnored let notificationResponder: TransferNotificationResponder
  @ObservationIgnored private(set) lazy var capture = BankSmsCapture(
    applicationSupportDirectory: directories.applicationSupport
  ) { [weak self] in
    // Before the database opens there is nothing to drain into; the drain at open picks the SMS up.
    self?.session?.inboxDrainer.drain()
  }
  @ObservationIgnored private(set) lazy var householdCloud = CloudKitHousehold { [weak self] in self?.topViewController() }
  /// The app's main window, for presenting system sheets like iCloud sharing.
  @ObservationIgnored weak var appWindow: UIWindow?

  init(directories: AppDirectories) {
    self.directories = directories
    keyValueStore = KeyValueStore(fileURL: directories.database.appendingPathComponent("ExpoSQLiteStorage"))
    appLock = AppLock(keyValueStore: keyValueStore, activity: currentAppActivity())
    notificationResponder = TransferNotificationResponder(replies: TransferReplyStore(appGroupContainer: directories.appGroupContainer))
  }

  var session: AppSession? {
    if case .ready(let session) = startup { session } else { nil }
  }

  func start() {
    notificationResponder.install()
    appLock.watchAppActivity()
    openDatabase()
  }

  /// Never deletes or recreates anything: a failure is shown with "Try again", which calls this again.
  @discardableResult
  func openDatabase() -> Task<Void, Never> {
    startup = .opening
    let directory = directories.database
    return Task {
      // On a background launch for the intent, iOS could suspend the app before the inbox drain that follows.
      await withBackgroundTask(named: "Open the database") {
        do {
          let database = try await Task.detached { Database(connection: try openAppDatabase(in: directory)) }.value
          let session = AppSession(database: database, directories: directories, householdCloud: householdCloud)
          startup = .ready(session)
          session.start()
        } catch {
          startup = .failed(message: describeError(error))
        }
      }
    }
  }

  func topViewController() -> UIViewController? {
    var top = appWindow?.rootViewController
    while let presented = top?.presentedViewController { top = presented }
    return top
  }
}

/// What exists once the database is open; screens only appear then, so they can rely on it.
@Observable
@MainActor
final class AppSession {
  @ObservationIgnored let database: Database
  @ObservationIgnored let inboxDrainer: InboxDrainer
  @ObservationIgnored let household: HouseholdController

  init(database: Database, directories: AppDirectories, householdCloud: any HouseholdCloud) {
    self.database = database
    inboxDrainer = InboxDrainer(
      database: database,
      inbox: BankSmsInboxStore(applicationSupportDirectory: directories.applicationSupport),
      replies: TransferReplyStore(appGroupContainer: directories.appGroupContainer)
    )
    household = HouseholdController(database: database, cloud: householdCloud)
  }

  func start() {
    inboxDrainer.start()
    household.start()
  }
}
