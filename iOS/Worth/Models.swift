import Foundation
import SwiftData

// MARK: - Account kind & category

/// Whether a line item adds to (asset) or subtracts from (liability) net worth.
enum AccountKind: String, CaseIterable, Codable, Identifiable {
    case asset
    case liability
    var id: String { rawValue }
    var label: String { self == .asset ? "Asset" : "Liability" }
    /// Sign applied to the value when summing into net worth.
    var sign: Double { self == .asset ? 1 : -1 }
}

/// A grouping bucket for accounts. Stored as a raw string on the model so the schema stays
/// CloudKit-mirroring compatible (no enums on the @Model itself).
enum AccountCategory: String, CaseIterable, Codable, Identifiable {
    case cash
    case investments
    case retirement
    case property
    case vehicle
    case other
    case creditCard
    case loan
    case mortgage

    var id: String { rawValue }

    var label: String {
        switch self {
        case .cash: return "Cash"
        case .investments: return "Investments"
        case .retirement: return "Retirement"
        case .property: return "Property"
        case .vehicle: return "Vehicle"
        case .other: return "Other"
        case .creditCard: return "Credit Card"
        case .loan: return "Loan"
        case .mortgage: return "Mortgage"
        }
    }

    var symbol: String {
        switch self {
        case .cash: return "banknote"
        case .investments: return "chart.line.uptrend.xyaxis"
        case .retirement: return "figure.walk"
        case .property: return "house"
        case .vehicle: return "car"
        case .other: return "square.grid.2x2"
        case .creditCard: return "creditcard"
        case .loan: return "doc.text"
        case .mortgage: return "building.columns"
        }
    }

    var kind: AccountKind {
        switch self {
        case .cash, .investments, .retirement, .property, .vehicle, .other:
            return .asset
        case .creditCard, .loan, .mortgage:
            return .liability
        }
    }

    static func categories(for kind: AccountKind) -> [AccountCategory] {
        allCases.filter { $0.kind == kind }
    }
}

// MARK: - Account (a single asset or liability line item)

/// One tracked balance — an asset or a liability. All properties have defaults and there are no
/// unique constraints, so the schema is CloudKit-mirroring compatible.
@Model
final class Account {
    var id: UUID = UUID()
    var name: String = ""
    /// Raw `AccountKind`.
    var kindRaw: String = AccountKind.asset.rawValue
    /// Raw `AccountCategory`.
    var categoryRaw: String = AccountCategory.cash.rawValue
    /// Current balance, always stored as a positive magnitude. The kind decides the sign.
    var balance: Double = 0
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now

    init(id: UUID = UUID(), name: String = "", kind: AccountKind = .asset,
         category: AccountCategory = .cash, balance: Double = 0,
         createdAt: Date = .now, updatedAt: Date = .now) {
        self.id = id
        self.name = name
        self.kindRaw = kind.rawValue
        self.categoryRaw = category.rawValue
        self.balance = balance
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var kind: AccountKind { AccountKind(rawValue: kindRaw) ?? .asset }
    var category: AccountCategory { AccountCategory(rawValue: categoryRaw) ?? .cash }

    /// Magnitude is always stored non-negative; this returns the signed contribution to net worth.
    var signedValue: Double { kind.sign * abs(balance) }
}

// MARK: - Snapshot (a periodic capture of total net worth)

/// A point-in-time capture of net worth plus a frozen per-category breakdown (stored as JSON so
/// the breakdown survives even after the underlying accounts change). CloudKit-mirroring compatible.
@Model
final class Snapshot {
    var id: UUID = UUID()
    var date: Date = Date.now
    var totalAssets: Double = 0
    var totalLiabilities: Double = 0
    /// JSON-encoded `[CategoryAmount]` — the frozen breakdown at capture time.
    var breakdownJSON: String = "[]"
    /// Optional user note.
    var note: String = ""

    init(id: UUID = UUID(), date: Date = .now, totalAssets: Double = 0,
         totalLiabilities: Double = 0, breakdown: [CategoryAmount] = [], note: String = "") {
        self.id = id
        self.date = date
        self.totalAssets = totalAssets
        self.totalLiabilities = totalLiabilities
        self.breakdownJSON = CategoryAmount.encode(breakdown)
        self.note = note
    }

    /// Net worth at capture = assets − liabilities.
    var netWorth: Double { totalAssets - totalLiabilities }

    var breakdown: [CategoryAmount] { CategoryAmount.decode(breakdownJSON) }
}

// MARK: - CategoryAmount (frozen breakdown row, also used for live grouping)

/// A category's signed total. Codable so it can be frozen into a Snapshot and decoded for deltas.
struct CategoryAmount: Codable, Identifiable, Hashable {
    var categoryRaw: String
    var amount: Double            // signed (assets positive, liabilities negative)

    var id: String { categoryRaw }
    var category: AccountCategory { AccountCategory(rawValue: categoryRaw) ?? .other }

    init(category: AccountCategory, amount: Double) {
        self.categoryRaw = category.rawValue
        self.amount = amount
    }

    static func encode(_ items: [CategoryAmount]) -> String {
        guard let data = try? JSONEncoder().encode(items),
              let s = String(data: data, encoding: .utf8) else { return "[]" }
        return s
    }

    static func decode(_ json: String) -> [CategoryAmount] {
        guard let data = json.data(using: .utf8),
              let items = try? JSONDecoder().decode([CategoryAmount].self, from: data) else { return [] }
        return items
    }
}
