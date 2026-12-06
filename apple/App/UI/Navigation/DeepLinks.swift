import Foundation
import SpentryCore

enum DeepLinkDestination: Equatable, Sendable {
  case home
  case route(Route)
  case sheet(Sheet)
}

private let deepLinkSchemes: Set<String> = ["spentry", "com.maisaan.spentry"]

/// The Expo Router paths: `spentry://review`, `spentry://category/food?month=2026-11&source=BML`,
/// `spentry://transaction/12`, `spentry://add?slip=…`, `spentry://choose-category?transactionId=12`, ….
func deepLinkDestination(_ url: URL) -> DeepLinkDestination? {
  guard let scheme = url.scheme?.lowercased(), deepLinkSchemes.contains(scheme),
    let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
  else { return nil }

  // `spentry://review` puts the first segment in the host; `spentry:///review` puts it in the path.
  let segments = ([components.host ?? ""] + components.path.split(separator: "/").map(String.init))
    .filter { !$0.isEmpty }
  let query = Dictionary(
    (components.queryItems ?? []).compactMap { item in item.value.map { (item.name, $0) } },
    uniquingKeysWith: { first, _ in first }
  )

  switch segments {
  case []: return .home
  case ["review"]: return .route(.review)
  case ["setup"]: return .route(.setup)
  case ["capture-log"]: return .route(.captureLog)
  case ["settings"]: return .route(.settings)
  case ["lending"]: return .route(.lending)
  case ["household"]: return .route(.household)
  case let segments where segments.count == 2 && segments[0] == "category":
    return .route(.category(id: segments[1], month: query["month"], source: query["source"]))
  case ["add"]: return .sheet(.add(slip: decodeSlipParam(query["slip"])))
  case let segments where segments.count == 2 && segments[0] == "transaction":
    return Int(segments[1]).map { .sheet(.transaction(id: $0)) }
  case ["choose-category"]: return query["transactionId"].flatMap(Int.init).map { .sheet(.chooseCategory(transactionId: $0)) }
  case ["add-repayment"]: return query["lendingId"].flatMap(Int.init).map { .sheet(.addRepayment(lendingId: $0)) }
  case ["household-create"]: return .sheet(.householdCreate)
  case ["household-join"]: return .sheet(.householdJoin)
  case ["household-ratio"]: return .sheet(.householdRatio)
  default: return nil
  }
}
