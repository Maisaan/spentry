import Testing
@testable import SpentryCore

func expectError(containing text: String, sourceLocation: SourceLocation = #_sourceLocation, _ body: () throws -> Void) {
  let error = #expect(throws: (any Error).self, sourceLocation: sourceLocation) { try body() }
  expectMessage(of: error, containing: text, sourceLocation: sourceLocation)
}

func expectError(
  containing text: String, sourceLocation: SourceLocation = #_sourceLocation, _ body: () async throws -> Void
) async {
  let error = await #expect(throws: (any Error).self, sourceLocation: sourceLocation) { try await body() }
  expectMessage(of: error, containing: text, sourceLocation: sourceLocation)
}

private func expectMessage(of error: (any Error)?, containing text: String, sourceLocation: SourceLocation) {
  guard let error else { return }
  #expect(error.localizedDescription.contains(text), "\(error)", sourceLocation: sourceLocation)
}
