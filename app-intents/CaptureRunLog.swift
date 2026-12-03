import Foundation

/// One run of the Log Bank SMS intent. Holds no SMS text.
struct CaptureRun: Codable {
  enum Outcome: String, Codable {
    case started, stored, completed, failed
  }

  let id: String
  let startedAtMs: Double
  let messageLength: Int
  let deviceWasLocked: Bool
  let processAgeSeconds: Double?
  var outcome: Outcome = .started
  var failure: String?
  var inboxReceivedAtMs: Double?
}

enum CaptureRunLog {
  private static let keptRunCount = 500

  static func begin(message: String, deviceWasLocked: Bool) -> CaptureRun {
    let startedAtMs = (Date().timeIntervalSince1970 * 1000).rounded()
    let run = CaptureRun(
      id: "\(Int64(startedAtMs))-\(UUID().uuidString)",
      startedAtMs: startedAtMs,
      messageLength: message.trimmingCharacters(in: .whitespacesAndNewlines).count,
      deviceWasLocked: deviceWasLocked,
      processAgeSeconds: processAgeSeconds()
    )
    save(run)
    try? dropOldestRuns()
    return run
  }

  static func save(_ run: CaptureRun) {
    // A log that can't be written must not stop the SMS from being saved, and with no SMS text in it
    // the file needs no protection, so it can record a run that fails because the phone is locked.
    try? JSONEncoder().encode(run).write(to: fileURL(for: run.id), options: [.atomic, .noFileProtection])
  }

  static func runs() throws -> [CaptureRun] {
    try runFiles().map { try JSONDecoder().decode(CaptureRun.self, from: Data(contentsOf: $0)) }
  }

  private static func dropOldestRuns() throws {
    for file in try runFiles().dropLast(keptRunCount) {
      try FileManager.default.removeItem(at: file)
    }
  }

  private static func runFiles() throws -> [URL] {
    try FileManager.default
      .contentsOfDirectory(at: try directory(), includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
      .filter { $0.pathExtension == "json" }
      .sorted { $0.lastPathComponent < $1.lastPathComponent }
  }

  private static func fileURL(for id: String) throws -> URL {
    try directory().appendingPathComponent(id).appendingPathExtension("json")
  }

  private static func directory() throws -> URL {
    try DeviceOnlyDirectory.url(named: "BankSmsCaptureRuns")
  }

  private static func processAgeSeconds() -> Double? {
    var process = kinfo_proc()
    var size = MemoryLayout<kinfo_proc>.stride
    var query = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
    guard sysctl(&query, UInt32(query.count), &process, &size, nil, 0) == 0 else { return nil }
    let launchedAt = process.kp_proc.p_starttime
    return Date().timeIntervalSince1970 - (Double(launchedAt.tv_sec) + Double(launchedAt.tv_usec) / 1_000_000)
  }
}
