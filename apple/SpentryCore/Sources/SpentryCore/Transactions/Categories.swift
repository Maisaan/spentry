import Foundation

public enum CategoryId: String, Codable, Sendable, CaseIterable {
  case groceries, food, shopping, health, toiletries, baby, transport, bills, subscriptions, transfers, other
}

public struct Category: Equatable, Sendable, Identifiable {
  public let id: CategoryId
  public let label: String
  /// The iconsax bulk icon's name in the Expo app (`src/components/iconsax-bulk-paths.ts`).
  public let icon: String
  public let lightColor: String
  public let darkColor: String
}

public let categories: [Category] = [
  Category(id: .groceries, label: "Groceries", icon: "cart", lightColor: "#218a45", darkColor: "#40a35c"),
  Category(id: .food, label: "Food & drink", icon: "reserve", lightColor: "#b36300", darkColor: "#ce7c22"),
  Category(id: .shopping, label: "Shopping", icon: "bag", lightColor: "#b95a93", darkColor: "#d472ac"),
  Category(id: .health, label: "Health", icon: "health", lightColor: "#962d36", darkColor: "#b1464c"),
  Category(id: .toiletries, label: "Toiletries", icon: "brush", lightColor: "#4b5fc4", darkColor: "#6476d9"),
  Category(id: .baby, label: "Baby", icon: "happyEmoji", lightColor: "#c8553d", darkColor: "#e06b51"),
  Category(id: .transport, label: "Transport", icon: "car", lightColor: "#0465af", darkColor: "#2b7ec9"),
  Category(id: .bills, label: "Bills", icon: "receipt", lightColor: "#9b8400", darkColor: "#b49d12"),
  Category(id: .subscriptions, label: "Subscriptions", icon: "videoPlay", lightColor: "#5f439c", darkColor: "#765bb6"),
  Category(id: .transfers, label: "Transfers", icon: "swap", lightColor: "#008495", darkColor: "#009dae"),
  Category(id: .other, label: "Other", icon: "category", lightColor: "#8E8E93", darkColor: "#8E8E93"),
]

public func categoryById(_ id: CategoryId) -> Category {
  categories.first { $0.id == id } ?? categories[categories.count - 1]
}

public func isCategoryId(_ value: String) -> Bool {
  CategoryId(rawValue: value) != nil
}

// First match wins, so the more specific patterns come first. Names are as the bank writes them.
private let merchantRules: [(NSRegularExpression, CategoryId)] = ([
  (#"NETFLIX|SPOTIFY|APPLE\.COM|ICLOUD|YOUTUBE|DISNEY|OPENAI|CHATGPT|ANTHROPIC|CLAUDE\.AI"#, .subscriptions),
  (#"BABY"#, .baby),
  (#"PHARM|CLINIC|HOSPITAL|MEDIC|DENTAL|HEALTH|ADK|IGMH|TREE TOP"#, .health),
  (#"DHIRAAGU|OOREDOO|STELCO|FENAKA|MWSC|ELECTRIC|WATER|INTERNET"#, .bills),
  (#"FUEL|PETROL|TAXI|FERRY|PARKING|UBER|AIRPORT|MACL"#, .transport),
  (#"CAFE|COFFEE|RESTAURANT|BAKERY|PIZZA|BURGER|GRILL|KITCHEN|FOOD|EATERY|DINER"#, .food),
  (#"MART|SUPERMARKET|GROCER|FRESH|MARKET|AGORA|REDWAVE|(?<![A-Za-z0-9_])STO(?![A-Za-z0-9_])"#, .groceries),
] as [(String, CategoryId)]).map { (try! NSRegularExpression(pattern: $0.0, options: [.caseInsensitive]), $0.1) }

public func guessCategory(_ merchantInSms: String) -> CategoryId {
  merchantRules.first { $0.0.matches(merchantInSms) }?.1 ?? .other
}
