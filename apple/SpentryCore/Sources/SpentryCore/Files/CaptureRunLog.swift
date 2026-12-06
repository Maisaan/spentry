import Foundation

/// One run of the Log Bank SMS intent, started by the Shortcuts automation. Holds no SMS text.
/// On disk the times are `startedAtMs` and `inboxReceivedAtMs`, as the Expo build reads them.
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

  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    id = try container.decode(String.self, forKey: .id)
    startedAt = try container.decodeEpochMs(forKey: .startedAt)
    messageLength = try container.decode(Int.self, forKey: .messageLength)
    deviceWasLocked = try container.decode(Bool.self, forKey: .deviceWasLocked)
    processAgeSeconds = try container.decodeIfPresent(Double.self, forKey: .processAgeSeconds)
    outcome = try container.decode(Outcome.self, forKey: .outcome)
    failure = try container.decodeIfPresent(String.self, forKey: .failure)
    inboxReceivedAt = try container.decodeEpochMsIfPresent(forKey: .inboxReceivedAt)
  }
}

public struct CaptureRunLog: Sendable {
  public static let keptRunCount = 500
  // With no SMS text in it the file needs no protection, so it can record a run that fails because the phone is locked.
  public static let writingProtection: Data.WritingOptions = .noFileProtection

  private let folder: JsonFileFolder<CaptureRun>

  public init(applicationSupportDirectory: URL = .applicationSupportDirectory) {
    folder = JsonFileFolder(name: "BankSmsCaptureRuns", in: applicationSupportDirectory)
  }

  public func begin(
    message: String, deviceWasLocked: Bool, startedAt: EpochMs = roundedNowMs(), processAgeSeconds: Double? = currentProcessAgeSeconds()
  ) -> CaptureRun {
    let run = CaptureRun(
      id: timestampedEntryId(atMs: startedAt),
      startedAt: startedAt,
      messageLength: message.trimmingCharacters(in: .whitespacesAndNewlines).count,
      deviceWasLocked: deviceWasLocked,
      processAgeSeconds: processAgeSeconds
    )
    save(run)
    try? dropOldestRuns()
    return run
  }

  public func save(_ run: CaptureRun) {
    // A log that can't be written must not stop the SMS from being saved.
    try? folder.write(run, id: run.id, protection: Self.writingProtection)
  }

  public func runs() throws -> [CaptureRun] {
    try folder.entries()
  }

  private func dropOldestRuns() throws {
    for file in try folder.files().dropLast(Self.keptRunCount) {
      try FileManager.default.removeItem(at: file)
    }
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
