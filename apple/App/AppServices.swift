import Observation
import SpentryCore
import UIKit

/// Where the app keeps its data; tests point these at temporary folders.
struct AppDirectories: Sendable {
  var database: URL
  /// Where the earlier build kept the database folder; moved to `database` on the first open.
  var legacyDatabase: URL
  var applicationSupport: URL
  var appGroupContainer: URL?

  static var live: AppDirectories {
    AppDirectories(
      database: URL.applicationSupportDirectory.appending(path: "Database", directoryHint: .isDirectory),
      legacyDatabase: URL.documentsDirectory.appending(path: "SQLite", directoryHint: .isDirectory),
      applicationSupport: .applicationSupportDirectory,
      appGroupContainer: FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: TransferReplyStore.appGroup)
    )
  }

  var settings: SettingsStore {
    SettingsStore(
      fileURL: applicationSupport.appending(path: SettingsStore.fileName, directoryHint: .notDirectory),
      legacyFolders: [legacyDatabase, database]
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

  static let shared: AppServices = AppServices(
    directories: .live,
    householdCloud: CloudKitHousehold { AppServices.shared.topViewController() }
  )

  private(set) var startup: Startup = .opening

  let directories: AppDirectories
  let settings: SettingsStore
  let appLock: AppLock
  let notificationResponder: TransferNotificationResponder
  let householdCloud: any HouseholdCloud
  @ObservationIgnored private(set) lazy var capture = BankSmsCapture(
    applicationSupportDirectory: directories.applicationSupport
  ) { [weak self] in
    self?.drainInboxIntoDatabase()
  }
  /// The app's main window, for presenting system sheets like iCloud sharing.
  @ObservationIgnored weak var appWindow: UIWindow?
  @ObservationIgnored private var opening: Task<Void, Never>?
  @ObservationIgnored private var reopenObservers: [NotificationCenter.ObservationToken] = []

  init(directories: AppDirectories, householdCloud: any HouseholdCloud) {
    self.directories = directories
    self.householdCloud = householdCloud
    settings = directories.settings
    appLock = AppLock(settings: settings, activity: currentAppActivity())
    notificationResponder = TransferNotificationResponder(replies: TransferReplyStore(appGroupContainer: directories.appGroupContainer))
  }

  var session: AppSession? {
    if case .ready(let session) = startup { session } else { nil }
  }

  func start() {
    notificationResponder.install()
    appLock.watchAppActivity()
    // A database that couldn't open before the first unlock, or while the app was away, opens once it can.
    reopenObservers = [
      NotificationCenter.default.addObserver(of: UIApplication.self, for: .didBecomeActive) { [weak self] _ in
        self?.reopenDatabaseIfFailed()
      },
      NotificationCenter.default.addObserver(of: UIApplication.self, for: .protectedDataDidBecomeAvailable) { [weak self] _ in
        self?.reopenDatabaseIfFailed()
      },
    ]
    openDatabase()
  }

  /// Never deletes or recreates anything: a failure is shown with "Try again", and retried whenever the app becomes
  /// active, protected data becomes available or the intent saves an SMS. While an open is running, returns it.
  @discardableResult
  func openDatabase() -> Task<Void, Never> {
    if let opening { return opening }
    startup = .opening
    let directories = directories
    // On a background launch for the intent, iOS could suspend the app before the inbox drain that follows.
    let task = startBackgroundTask(named: "Open the database") { [self] in
      do {
        let database = try await Task.detached {
          try moveLegacyDatabaseFolder(from: directories.legacyDatabase, to: directories.database)
          return Database(connection: try openAppDatabase(in: directories.database))
        }.value
        let session = AppSession(database: database, directories: directories, householdCloud: householdCloud)
        startup = .ready(session)
        session.start()
      } catch {
        startup = .failed(message: error.localizedDescription)
      }
      opening = nil
    }
    opening = task
    return task
  }

  func topViewController() -> UIViewController? {
    var top = appWindow?.rootViewController
    // A controller on its way out can't present, so stop below it.
    while let presented = top?.presentedViewController, !presented.isBeingDismissed { top = presented }
    return top
  }

  private func reopenDatabaseIfFailed() {
    if case .failed = startup { openDatabase() }
  }

  private func drainInboxIntoDatabase() {
    switch startup {
    case .ready(let session): session.inboxDrainer.drain()
    case .failed: openDatabase()
    // The drain that follows the open picks the SMS up.
    case .opening: break
    }
  }
}

/// What exists once the database is open; screens only appear then, so they can rely on it.
@Observable
@MainActor
final class AppSession {
  let database: Database
  let inboxDrainer: InboxDrainer
  let household: HouseholdController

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
