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

  static let shared: AppServices = AppServices(
    directories: .live,
    householdCloud: CloudKitHousehold { AppServices.shared.topViewController() }
  )

  private(set) var startup: Startup = .opening

  @ObservationIgnored let directories: AppDirectories
  @ObservationIgnored let keyValueStore: KeyValueStore
  @ObservationIgnored let appLock: AppLock
  @ObservationIgnored let notificationResponder: TransferNotificationResponder
  @ObservationIgnored let householdCloud: any HouseholdCloud
  @ObservationIgnored private(set) lazy var capture = BankSmsCapture(
    applicationSupportDirectory: directories.applicationSupport
  ) { [weak self] in
    self?.drainInboxIntoDatabase()
  }
  /// The app's main window, for presenting system sheets like iCloud sharing.
  @ObservationIgnored weak var appWindow: UIWindow?
  @ObservationIgnored private var opening: Task<Void, Never>?
  @ObservationIgnored private var reopenObservers: [any NSObjectProtocol] = []

  init(directories: AppDirectories, householdCloud: any HouseholdCloud) {
    self.directories = directories
    self.householdCloud = householdCloud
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
    // A database that couldn't open before the first unlock, or while the app was away, opens once it can.
    let reopenEvents = [UIApplication.didBecomeActiveNotification, UIApplication.protectedDataDidBecomeAvailableNotification]
    reopenObservers = reopenEvents.map { name in
      NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
        MainActor.assumeIsolated { self?.reopenDatabaseIfFailed() }
      }
    }
    openDatabase()
  }

  /// Never deletes or recreates anything: a failure is shown with "Try again", and retried whenever the app becomes
  /// active, protected data becomes available or the intent saves an SMS. While an open is running, returns it.
  @discardableResult
  func openDatabase() -> Task<Void, Never> {
    if let opening { return opening }
    startup = .opening
    let directory = directories.database
    // On a background launch for the intent, iOS could suspend the app before the inbox drain that follows.
    let task = startBackgroundTask(named: "Open the database") { [self] in
      do {
        let database = try await Task.detached { Database(connection: try openAppDatabase(in: directory)) }.value
        let session = AppSession(database: database, directories: directories, householdCloud: householdCloud)
        startup = .ready(session)
        session.start()
      } catch {
        startup = .failed(message: describeError(error))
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
