import ExpoModulesCore

public final class TransferRepliesModule: Module {
  public func definition() -> ModuleDefinition {
    Name("TransferReplies")

    AsyncFunction("entries") { () throws -> [[String: Any]] in
      try TransferReplyStore.entries().map { reply in
        var entry: [String: Any] = ["id": reply.id, "smsMessage": reply.smsMessage, "action": reply.action.rawValue]
        if let text = reply.text { entry["text"] = text }
        return entry
      }
    }

    AsyncFunction("removeEntry") { (id: String) throws in
      try TransferReplyStore.remove(id: id)
    }
  }
}
