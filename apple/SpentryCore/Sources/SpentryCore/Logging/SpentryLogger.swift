import os

extension Logger {
  public init(category: String) {
    self.init(subsystem: "com.maisaan.spentry", category: category)
  }
}
