import Foundation
import SwiftData
import SwiftUI

/// App state: owns the SwiftData store, derives the live net-worth totals from the accounts,
/// records periodic snapshots, and enforces the free/pro limits at the model layer.
/// Totals are ALWAYS derived from the accounts — never stored truth.
@MainActor
final class AppModel: ObservableObject {
    let container: ModelContainer
    weak var store: Store?

    /// Free tier keeps the most recent `freeSnapshotLimit` snapshots; older ones are pruned so
    /// the trend stays meaningful but the full history is a Pro feature. Pro = unlimited.
    static let freeSnapshotLimit = 5

    @Published private(set) var accounts: [Account] = []
    @Published private(set) var snapshots: [Snapshot] = []

    // Live, derived figures.
    @Published private(set) var totalAssets = 0.0
    @Published private(set) var totalLiabilities = 0.0

    init(container: ModelContainer) {
        self.container = container
        #if DEBUG
        seedIfRequested()
        #endif
        refresh()
    }

    // MARK: Container (offline-first; CloudKit private-DB mirroring when an iCloud account exists)

    static func makeContainer() -> ModelContainer {
        let schema = Schema([Account.self, Snapshot.self])
        // Only attempt CloudKit when the device actually has an iCloud account — avoids noisy
        // errors in the simulator and degrades gracefully to local-only (per spec).
        if FileManager.default.ubiquityIdentityToken != nil {
            let cloud = ModelConfiguration(schema: schema, cloudKitDatabase: .automatic)
            if let c = try? ModelContainer(for: schema, configurations: cloud) { return c }
        }
        let local = ModelConfiguration(schema: schema, cloudKitDatabase: .none)
        if let c = try? ModelContainer(for: schema, configurations: local) { return c }
        // Last resort so the app never crashes on launch.
        let mem = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try! ModelContainer(for: schema, configurations: mem)
    }

    // MARK: Derived net worth

    /// Live net worth = assets − liabilities, summed from the current accounts.
    var netWorth: Double { totalAssets - totalLiabilities }

    /// Net worth at the most recent snapshot, if any.
    var lastSnapshotNetWorth: Double? { snapshots.first?.netWorth }

    /// Change vs. the most recent snapshot (live net worth − last snapshot net worth).
    var changeSinceLastSnapshot: Double? {
        guard let last = lastSnapshotNetWorth else { return nil }
        return netWorth - last
    }

    // MARK: Refresh

    func refresh() {
        let accDesc = FetchDescriptor<Account>(sortBy: [SortDescriptor(\.createdAt, order: .forward)])
        accounts = (try? container.mainContext.fetch(accDesc)) ?? []

        let snapDesc = FetchDescriptor<Snapshot>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        snapshots = (try? container.mainContext.fetch(snapDesc)) ?? []

        totalAssets = accounts.filter { $0.kind == .asset }.reduce(0) { $0 + abs($1.balance) }
        totalLiabilities = accounts.filter { $0.kind == .liability }.reduce(0) { $0 + abs($1.balance) }
    }

    // MARK: Accounts (CRUD)

    func addAccount(name: String, kind: AccountKind, category: AccountCategory, balance: Double) {
        let ctx = container.mainContext
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let acc = Account(name: trimmed.isEmpty ? category.label : trimmed,
                          kind: kind, category: category, balance: abs(balance))
        ctx.insert(acc)
        try? ctx.save()
        refresh()
    }

    func updateAccount(_ account: Account, name: String, kind: AccountKind,
                       category: AccountCategory, balance: Double) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        account.name = trimmed.isEmpty ? category.label : trimmed
        account.kindRaw = kind.rawValue
        account.categoryRaw = category.rawValue
        account.balance = abs(balance)
        account.updatedAt = .now
        try? container.mainContext.save()
        refresh()
    }

    func deleteAccount(_ account: Account) {
        container.mainContext.delete(account)
        try? container.mainContext.save()
        refresh()
    }

    // MARK: Live grouping

    /// Signed per-category totals for the current accounts, sorted by magnitude (largest first).
    func liveBreakdown() -> [CategoryAmount] {
        var sums: [AccountCategory: Double] = [:]
        for a in accounts {
            sums[a.category, default: 0] += a.signedValue
        }
        return sums.map { CategoryAmount(category: $0.key, amount: $0.value) }
            .sorted { abs($0.amount) > abs($1.amount) }
    }

    func accounts(in category: AccountCategory) -> [Account] {
        accounts.filter { $0.category == category }
    }

    // MARK: Snapshots

    /// Whether the user is allowed to take another snapshot right now.
    /// Free users are capped — the model prunes to `freeSnapshotLimit`, so this is always allowed
    /// (oldest is pruned), but we still surface whether they're *about* to lose history.
    var canTakeSnapshot: Bool {
        // Require at least one account so an empty snapshot can't be recorded.
        !accounts.isEmpty
    }

    /// True when taking a snapshot would push a free user past the visible-history limit
    /// (used to nudge toward Pro without blocking the core action).
    var snapshotWouldPruneHistory: Bool {
        guard store?.isPro != true else { return false }
        return snapshots.count >= Self.freeSnapshotLimit
    }

    /// Record a snapshot of the current net worth + frozen breakdown. Enforces the free cap by
    /// pruning the oldest snapshots beyond `freeSnapshotLimit` (Pro keeps them all).
    @discardableResult
    func takeSnapshot(note: String = "") -> Snapshot? {
        guard canTakeSnapshot else { return nil }
        let ctx = container.mainContext
        let snap = Snapshot(date: .now,
                            totalAssets: totalAssets,
                            totalLiabilities: totalLiabilities,
                            breakdown: liveBreakdown(),
                            note: note.trimmingCharacters(in: .whitespacesAndNewlines))
        ctx.insert(snap)
        try? ctx.save()
        enforceSnapshotLimit()
        refresh()
        return snap
    }

    func deleteSnapshot(_ snapshot: Snapshot) {
        container.mainContext.delete(snapshot)
        try? container.mainContext.save()
        refresh()
    }

    /// Free users see only the most recent `freeSnapshotLimit` snapshots; this hard-prunes older
    /// ones at the data layer so the free/pro split is enforced in the store, not just the UI.
    private func enforceSnapshotLimit() {
        guard store?.isPro != true else { return }
        let desc = FetchDescriptor<Snapshot>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        let all = (try? container.mainContext.fetch(desc)) ?? []
        guard all.count > Self.freeSnapshotLimit else { return }
        for old in all[Self.freeSnapshotLimit...] {
            container.mainContext.delete(old)
        }
        try? container.mainContext.save()
    }

    /// The snapshots a user is allowed to *view*. Pro = all; free = the most recent N.
    /// This re-checks the verified entitlement via the store, not UI state alone.
    func visibleSnapshots() -> [Snapshot] {
        if store?.isPro == true { return snapshots }
        return Array(snapshots.prefix(Self.freeSnapshotLimit))
    }

    /// Delta between two adjacent snapshots (newer − older) in net worth and per category.
    /// Per-category map keyed by category raw string. Pro-only at the call site; computed here.
    nonisolated static func delta(from older: Snapshot, to newer: Snapshot) -> (net: Double, categories: [String: Double]) {
        let net = newer.netWorth - older.netWorth
        var byCat: [String: Double] = [:]
        let oldMap = Dictionary(older.breakdown.map { ($0.categoryRaw, $0.amount) }, uniquingKeysWith: { a, _ in a })
        let newMap = Dictionary(newer.breakdown.map { ($0.categoryRaw, $0.amount) }, uniquingKeysWith: { a, _ in a })
        let keys = Set(oldMap.keys).union(newMap.keys)
        for k in keys {
            byCat[k] = (newMap[k] ?? 0) - (oldMap[k] ?? 0)
        }
        return (net, byCat)
    }

    // MARK: CSV export (Pro)

    /// Build a CSV of all snapshots. Returns nil if not Pro (re-checks the store, defense-in-depth).
    func exportSnapshotsCSV() -> String? {
        guard store?.isPro == true else { return nil }
        let df = ISO8601DateFormatter()
        var lines = ["date,assets,liabilities,net_worth,note"]
        for s in snapshots.sorted(by: { $0.date < $1.date }) {
            let note = s.note.replacingOccurrences(of: ",", with: " ").replacingOccurrences(of: "\n", with: " ")
            lines.append("\(df.string(from: s.date)),\(s.totalAssets),\(s.totalLiabilities),\(s.netWorth),\(note)")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: Account deletion / reset

    /// Erase all on-device data (used by Delete Account / Reset).
    func deleteAllData() {
        let ctx = container.mainContext
        try? ctx.delete(model: Account.self)
        try? ctx.delete(model: Snapshot.self)
        try? ctx.save()
        refresh()
    }

    // MARK: DEBUG seeding (compiled out of Release)

    #if DEBUG
    private func seedIfRequested() {
        let env = ProcessInfo.processInfo.environment
        guard env["WORTH_SEED"] == "1" else { return }
        let ctx = container.mainContext
        guard ((try? ctx.fetch(FetchDescriptor<Account>()))?.isEmpty ?? true) else { return }

        let seedAccounts: [(String, AccountKind, AccountCategory, Double)] = [
            ("Checking", .asset, .cash, 8_200),
            ("Brokerage", .asset, .investments, 24_500),
            ("401(k)", .asset, .retirement, 61_000),
            ("Condo", .asset, .property, 320_000),
            ("Car", .asset, .vehicle, 18_000),
            ("Visa", .liability, .creditCard, 1_900),
            ("Student loan", .liability, .loan, 14_300),
            ("Mortgage", .liability, .mortgage, 245_000)
        ]
        for (name, kind, cat, bal) in seedAccounts {
            ctx.insert(Account(name: name, kind: kind, category: cat, balance: bal))
        }
        try? ctx.save()
        refresh()

        // A few historical snapshots so the trend chart has something to show.
        let cal = Calendar.current
        let bases: [(Int, Double)] = [(-120, 165_000), (-90, 172_000), (-60, 179_500), (-30, 186_000)]
        for (offset, net) in bases {
            if let day = cal.date(byAdding: .day, value: offset, to: .now) {
                let assets = net + 260_000
                let liabilities = 260_000.0
                let snap = Snapshot(date: day, totalAssets: assets, totalLiabilities: liabilities,
                                    breakdown: liveBreakdown())
                ctx.insert(snap)
            }
        }
        try? ctx.save()
        refresh()
    }
    #endif
}
