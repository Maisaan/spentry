internal import ExpoModulesCore

final class BankSmsInbox: Module {
  public func definition() -> ExpoModulesCore.ModuleDefinition {
    Name("BankSmsInbox")

    AsyncFunction("entries") { () throws -> [[String: Any]] in
      try BankSmsInboxStore.entries().map { entry in
        ["id": entry.id, "message": entry.message, "receivedAt": entry.receivedAtMs]
      }
    }

    AsyncFunction("removeEntry") { (id: String) throws in
      try BankSmsInboxStore.remove(id: id)
    }

    AsyncFunction("captureRuns") { () throws -> [[String: Any]] in
      try CaptureRunLog.runs().map { run in
        var fields: [String: Any] = [
          "id": run.id,
          "startedAt": run.startedAtMs,
          "outcome": run.outcome.rawValue,
          "messageLength": run.messageLength,
          "deviceWasLocked": run.deviceWasLocked,
        ]
        if let failure = run.failure { fields["failure"] = failure }
        if let processAgeSeconds = run.processAgeSeconds { fields["processAgeSeconds"] = processAgeSeconds }
        if let inboxReceivedAtMs = run.inboxReceivedAtMs { fields["inboxReceivedAt"] = inboxReceivedAtMs }
        return fields
      }
    }
  }
}
