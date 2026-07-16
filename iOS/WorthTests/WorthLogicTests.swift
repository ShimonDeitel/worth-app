import XCTest
import SwiftData
import StoreKit
@testable import Worth

/// Integration tests for the live logic: net-worth derivation from accounts, snapshot recording,
/// the free-tier snapshot cap (enforced at the model layer), Pro gating, and CSV export gating.
@MainActor
final class WorthLogicTests: XCTestCase {

    private func memoryModel() -> ModelContainer {
        try! ModelContainer(for: Account.self, Snapshot.self,
                            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }

    /// A Store whose isPro we can drive in DEBUG via the WORTH_FORCE_PRO env var is not available
    /// per-test, so we use a small fake by subclassing isn't possible (final). Instead we attach a
    /// real Store and rely on the env flag only where needed; most gating here is tested through the
    /// `store == nil` (treated as not-Pro) path plus the explicit limit math.

    // MARK: Net-worth derivation

    func testNetWorthDerivedFromAccounts() {
        let model = AppModel(container: memoryModel())
        XCTAssertEqual(model.netWorth, 0)

        model.addAccount(name: "Checking", kind: .asset, category: .cash, balance: 10_000)
        model.addAccount(name: "Brokerage", kind: .asset, category: .investments, balance: 25_000)
        model.addAccount(name: "Visa", kind: .liability, category: .creditCard, balance: 3_000)

        XCTAssertEqual(model.totalAssets, 35_000)
        XCTAssertEqual(model.totalLiabilities, 3_000)
        XCTAssertEqual(model.netWorth, 32_000)
    }

    func testLiveBreakdownGroupsBySignedCategory() {
        let model = AppModel(container: memoryModel())
        model.addAccount(name: "A", kind: .asset, category: .cash, balance: 1_000)
        model.addAccount(name: "B", kind: .asset, category: .cash, balance: 500)
        model.addAccount(name: "C", kind: .liability, category: .creditCard, balance: 200)

        let breakdown = model.liveBreakdown()
        XCTAssertEqual(breakdown.first { $0.category == .cash }?.amount, 1_500)
        XCTAssertEqual(breakdown.first { $0.category == .creditCard }?.amount, -200)
    }

    func testUpdateAndDeleteAccount() {
        let model = AppModel(container: memoryModel())
        model.addAccount(name: "Car", kind: .asset, category: .vehicle, balance: 20_000)
        let acc = model.accounts.first!
        model.updateAccount(acc, name: "Car", kind: .asset, category: .vehicle, balance: 18_000)
        XCTAssertEqual(model.totalAssets, 18_000)
        model.deleteAccount(acc)
        XCTAssertTrue(model.accounts.isEmpty)
        XCTAssertEqual(model.netWorth, 0)
    }

    // MARK: Snapshots

    func testSnapshotCapturesNetWorthAndChange() {
        let model = AppModel(container: memoryModel())
        model.addAccount(name: "Cash", kind: .asset, category: .cash, balance: 5_000)
        XCTAssertNil(model.changeSinceLastSnapshot)

        let snap = model.takeSnapshot()
        XCTAssertNotNil(snap)
        XCTAssertEqual(model.snapshots.count, 1)
        XCTAssertEqual(model.lastSnapshotNetWorth, 5_000)
        XCTAssertEqual(model.changeSinceLastSnapshot, 0)

        // Net worth grows; change reflects the live − last-snapshot delta.
        model.addAccount(name: "More", kind: .asset, category: .cash, balance: 2_000)
        XCTAssertEqual(model.changeSinceLastSnapshot, 2_000)
    }

    func testCannotSnapshotWithNoAccounts() {
        let model = AppModel(container: memoryModel())
        XCTAssertFalse(model.canTakeSnapshot)
        XCTAssertNil(model.takeSnapshot())
        XCTAssertEqual(model.snapshots.count, 0)
    }

    // MARK: Free-tier snapshot cap (enforced at the model/store layer)

    func testFreeTierPrunesBeyondLimit() {
        let model = AppModel(container: memoryModel())
        // No store attached → treated as NOT Pro → cap enforced.
        XCTAssertNil(model.store)
        model.addAccount(name: "Cash", kind: .asset, category: .cash, balance: 1_000)

        // Take more snapshots than the free limit.
        for _ in 0..<(AppModel.freeSnapshotLimit + 3) {
            _ = model.takeSnapshot()
        }
        XCTAssertEqual(model.snapshots.count, AppModel.freeSnapshotLimit,
                       "free users must never accumulate more than the visible cap")
        XCTAssertEqual(model.visibleSnapshots().count, AppModel.freeSnapshotLimit)
        XCTAssertTrue(model.snapshotWouldPruneHistory,
                      "at the cap, a free user is warned the oldest will be pruned")
    }

    // MARK: CSV export gating (Pro-only, re-checked at the data layer)

    func testCSVExportBlockedWithoutPro() {
        let model = AppModel(container: memoryModel())
        model.addAccount(name: "Cash", kind: .asset, category: .cash, balance: 1_000)
        _ = model.takeSnapshot()
        // store == nil → not Pro → export must return nil.
        XCTAssertNil(model.exportSnapshotsCSV(), "CSV export is a Pro feature and must be gated at the data layer")
    }

    // MARK: Store starts locked at the right price

    func testStoreStartsLockedAtRightPrice() async {
        let store = Store()
        try? await Task.sleep(for: .seconds(0.3))
        XCTAssertEqual(Store.productID, "worth_pro_unlock")
        XCTAssertEqual(store.displayPrice, "$0.99")
        XCTAssertFalse(store.isPro, "Pro must start locked")
    }
}
