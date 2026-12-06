import Observation
import SpentryCore
import UIKit
import os

/// Keeps this phone's household in step with CloudKit and offers the household actions the screens use.
@Observable
@MainActor
final class HouseholdController {
  static let pushDelay = Duration.milliseconds(500)

  /// The last sync problem, cleared by the next sync that works.
  private(set) var problem: String?
  private(set) var invite: HouseholdInvite?
  /// Counts each time an invite is read as waiting, even the same one again, so home offers it every time.
  private(set) var inviteArrivals = 0

  @ObservationIgnored private let database: Database
  @ObservationIgnored private let cloud: any HouseholdCloud
  @ObservationIgnored private var queue: Task<Void, Never>?
  @ObservationIgnored private var pushTimer: Task<Void, Never>?
  @ObservationIgnored private var listeners: [Task<Void, Never>] = []
  @ObservationIgnored private var activeObserver: (any NSObjectProtocol)?

  init(database: Database, cloud: any HouseholdCloud) {
    self.database = database
    self.cloud = cloud
  }

  func start() {
    let aligned = run { try await alignWithCloud(self.database, self.cloud) }
    Task {
      await aligned.value
      syncNow()
    }
    refreshInvite()

    let writes = database.writes.stream()
    let events = cloud.events()
    listeners = [
      Task { [weak self] in
        for await _ in writes { self?.schedulePush() }
      },
      Task { [weak self] in
        for await event in events {
          guard let self else { return }
          switch event {
          case .onInboxChange: run { try await drainHouseholdInbox(self.database, self.cloud) }
          case .onInvite: refreshInvite()
          }
        }
      },
    ]
    activeObserver = NotificationCenter.default.addObserver(
      forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
    ) { [weak self] _ in
      MainActor.assumeIsolated { _ = self?.syncNow() }
    }
  }

  @discardableResult
  func syncNow() -> Task<Void, Never> {
    run {
      try await drainHouseholdInbox(self.database, self.cloud)
      try await pushHousehold(self.database, self.cloud)
      try await self.cloud.syncNow()
    }
  }

  func create(name: String, myDisplayName: String) async throws {
    try await ensureICloud()
    let name = name.jsTrimmed
    let created = try await cloud.createHousehold(name: name)
    try await database.run {
      try startHousehold($0, name: name, myMemberId: created.myMemberId, isHead: true, myDisplayName: myDisplayName)
    }
    await syncNow().value
  }

  func manageMembers() async throws {
    try await cloud.presentSharing()
  }

  func join(myDisplayName: String) async throws {
    try await ensureICloud()
    let joined = try await cloud.acceptPendingInvite()
    invite = nil
    try await database.run {
      try startHousehold(
        $0, name: joined.householdName, myMemberId: joined.myMemberId, isHead: false, myDisplayName: myDisplayName)
    }
    await syncNow().value
  }

  func declineInvite() async throws {
    try await cloud.discardPendingInvite()
    invite = nil
  }

  func leave() async throws {
    try await cloud.leaveHousehold()
    try await database.run { try endHousehold($0) }
  }

  // One sync step at a time, so a drain and a push never interleave their writes.
  @discardableResult
  private func run(_ step: @escaping @MainActor () async throws -> Void) -> Task<Void, Never> {
    let previous = queue
    let next = Task {
      await previous?.value
      do {
        try await step()
        problem = nil
      } catch {
        problem = describeError(error)
      }
    }
    queue = next
    return next
  }

  private func schedulePush() {
    pushTimer?.cancel()
    pushTimer = Task {
      do {
        try await Task.sleep(for: Self.pushDelay)
      } catch {
        return
      }
      run { try await pushHousehold(self.database, self.cloud) }
    }
  }

  private func refreshInvite() {
    Task {
      do {
        invite = try await cloud.pendingInvite()
        if invite != nil { inviteArrivals += 1 }
      } catch {
        Logger(subsystem: "com.maisaan.spentry", category: "Household")
          .error("Couldn't read the pending invite: \(error, privacy: .public)")
      }
    }
  }

  private func ensureICloud() async throws {
    if try await cloud.accountStatus() != .available {
      throw SpentryError("Sign in to iCloud in Settings to use a household.")
    }
  }
}
