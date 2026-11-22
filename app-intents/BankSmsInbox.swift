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
  }
}
