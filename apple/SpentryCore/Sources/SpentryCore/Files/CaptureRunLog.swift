import Foundation
import os

/// One run of the Log Bank SMS intent, started by the Shortcuts automation. Holds no SMS text.
public struct CaptureRun: Codable, Equatable, Sendable {
  public enum Outcome: String, Codable, Sendable {
    /// `started` and `stored` mean iOS stopped the run before it finished.
    case started, stored, completed, failed
  }

  public let id: String
  public let startedAt: EpochMs
  public let messageLength: Int
  public let deviceWasLocked: Bool
  public let processAgeSeconds: Double?
  public var outcome: Outcome
  public var failure: String?
  /// Matches `received_at` of the SMS this run saved.
  public var inboxReceivedAt: EpochMs?

  public init(
    id: String, startedAt: EpochMs, messageLength: Int, deviceWasLocked: Bool, processAgeSeconds: Double?,
    outcome: Outcome = .started, failure: String? = nil, inboxReceivedAt: EpochMs? = nil
  ) {
    self.id = id
    self.startedAt = startedAt
    self.messageLength = messageLength
    self.deviceWasLocked = deviceWasLocked
    self.processAgeSeconds = processAgeSeconds
    self.outcome = outcome
    self.failure = failure
    self.inboxReceivedAt = inboxReceivedAt
  }

  private enum CodingKeys: String, CodingKey {
    case id
    case startedAt = "startedAtMs"
    case messageLength, deviceWasLocked, processAgeSeconds, outcome, failure
    case inboxReceivedAt = "inboxReceivedAtMs"
  }
}

public struct CaptureRunLog: Sendable {
  static let keptRunCount = 500
  static let keptRunAgeMs: EpochMs = 30 * 24 * 60 * 60 * 1000
  // With no SMS text in it the file needs no protection, so it can record a run that fails because the phone is locked.
  static let writingProtection: Data.WritingOptions = .noFileProtection

  private let folder: JsonFileFolder<CaptureRun>
  private var log: Logger { Logger(category: folder.name) }

  public init(applicationSupportDirectory: URL = .applicationSupportDirectory) {
    folder = JsonFileFolder(name: "BankSmsCaptureRuns", in: applicationSupportDirectory)
  }

  public func begin(
    message: String, deviceWasLocked: Bool, startedAt: EpochMs = nowMs(), processAgeSeconds: Double? = currentProcessAgeSeconds()
  ) -> CaptureRun {
    let run = CaptureRun(
      id: timestampedEntryId(atMs: startedAt),
      startedAt: startedAt,
      messageLength: message.trimmingCharacters(in: .whitespacesAndNewlines).count,
      deviceWasLocked: deviceWasLocked,
      processAgeSeconds: processAgeSeconds
    )
    save(run)
    do {
      try dropRuns(startedBefore: startedAt - Self.keptRunAgeMs)
    } catch {
      log.error("Couldn't drop old capture runs: \(error, privacy: .public)")
    }
    return run
  }

  // A log that can't be written must not stop the SMS from being saved.
  public func save(_ run: CaptureRun) {
    do {
      try folder.write(run, id: run.id, protection: Self.writingProtection)
    } catch {
      log.error("Couldn't save capture run \(run.id, privacy: .public): \(error, privacy: .public)")
    }
  }

  public func runs() throws -> [CaptureRun] {
    try folder.entries()
  }

  private func dropRuns(startedBefore cutoff: EpochMs) throws {
    let files = try folder.files()
    let tooOldCount = files.prefix { file in runStart(file).map { $0 < cutoff } ?? false }.count
    let overCapCount = files.count - Self.keptRunCount
    for file in files.prefix(max(tooOldCount, overCapCount, 0)) {
      try FileManager.default.removeItem(at: file)
    }
  }

  private func runStart(_ file: URL) -> EpochMs? {
    file.lastPathComponent.split(separator: "-", maxSplits: 1).first.flatMap { EpochMs($0) }
  }
}

/// Seconds since this process started, from the kernel's record of it.
public func currentProcessAgeSeconds() -> Double? {
  var process = kinfo_proc()
  var size = MemoryLayout<kinfo_proc>.stride
  var query = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
  guard sysctl(&query, UInt32(query.count), &process, &size, nil, 0) == 0 else { return nil }
  let launchedAt = process.kp_proc.p_starttime
  return Date().timeIntervalSince1970 - (Double(launchedAt.tv_sec) + Double(launchedAt.tv_usec) / 1_000_000)
}
