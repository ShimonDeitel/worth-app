import XCTest
@testable import Worth

/// Pure-logic tests for the net-worth model: signed values, categories, snapshot math and deltas.
final class WorthTests: XCTestCase {

    // MARK: Account signed value

    func testAssetIsPositiveLiabilityIsNegative() {
        let asset = Account(name: "Checking", kind: .asset, category: .cash, balance: 1000)
        let debt = Account(name: "Visa", kind: .liability, category: .creditCard, balance: 400)
        XCTAssertEqual(asset.signedValue, 1000)
        XCTAssertEqual(debt.signedValue, -400)
    }

    func testBalanceMagnitudeAlwaysPositive() {
        // Even if a negative is passed in, signedValue uses the kind, not the input sign.
        let debt = Account(name: "Loan", kind: .liability, category: .loan, balance: -500)
        XCTAssertEqual(debt.signedValue, -500, "liability of magnitude 500 contributes −500")
    }

    // MARK: Category ↔ kind consistency

    func testCategoryKindsAreConsistent() {
        XCTAssertEqual(AccountCategory.cash.kind, .asset)
        XCTAssertEqual(AccountCategory.investments.kind, .asset)
        XCTAssertEqual(AccountCategory.creditCard.kind, .liability)
        XCTAssertEqual(AccountCategory.mortgage.kind, .liability)
        // Filtering returns only the matching kind.
        XCTAssertTrue(AccountCategory.categories(for: .asset).allSatisfy { $0.kind == .asset })
        XCTAssertTrue(AccountCategory.categories(for: .liability).allSatisfy { $0.kind == .liability })
        XCTAssertFalse(AccountCategory.categories(for: .asset).isEmpty)
        XCTAssertFalse(AccountCategory.categories(for: .liability).isEmpty)
    }

    // MARK: Snapshot net worth + breakdown roundtrip

    func testSnapshotNetWorth() {
        let snap = Snapshot(totalAssets: 50_000, totalLiabilities: 12_000)
        XCTAssertEqual(snap.netWorth, 38_000)
    }

    func testBreakdownEncodeDecodeRoundtrip() {
        let items = [
            CategoryAmount(category: .cash, amount: 8_000),
            CategoryAmount(category: .creditCard, amount: -1_500)
        ]
        let snap = Snapshot(totalAssets: 8_000, totalLiabilities: 1_500, breakdown: items)
        let decoded = snap.breakdown
        XCTAssertEqual(decoded.count, 2)
        XCTAssertEqual(decoded.first { $0.category == .cash }?.amount, 8_000)
        XCTAssertEqual(decoded.first { $0.category == .creditCard }?.amount, -1_500)
    }

    func testBreakdownDecodeHandlesGarbage() {
        XCTAssertEqual(CategoryAmount.decode("not json"), [])
        XCTAssertEqual(CategoryAmount.decode("[]"), [])
    }

    // MARK: Snapshot-to-snapshot delta

    func testDeltaBetweenSnapshots() {
        let older = Snapshot(totalAssets: 100_000, totalLiabilities: 40_000,
                             breakdown: [CategoryAmount(category: .investments, amount: 60_000),
                                         CategoryAmount(category: .mortgage, amount: -40_000)])
        let newer = Snapshot(totalAssets: 120_000, totalLiabilities: 38_000,
                             breakdown: [CategoryAmount(category: .investments, amount: 82_000),
                                         CategoryAmount(category: .mortgage, amount: -38_000)])
        let d = AppModel.delta(from: older, to: newer)
        XCTAssertEqual(d.net, (120_000 - 38_000) - (100_000 - 40_000)) // 82_000 − 60_000 = 22_000
        XCTAssertEqual(d.net, 22_000)
        XCTAssertEqual(d.categories[AccountCategory.investments.rawValue], 22_000)
        XCTAssertEqual(d.categories[AccountCategory.mortgage.rawValue], 2_000) // −38k − (−40k) = +2k
    }

    // MARK: Money formatting (signed deltas)

    func testDeltaStringSigns() {
        XCTAssertTrue(Money.deltaString(0).first != "+" && Money.deltaString(0).first != "−")
        XCTAssertEqual(Money.deltaString(100).first, "+")
        XCTAssertEqual(Money.deltaString(-100).first, "−")
    }

    // MARK: Store

    @MainActor
    func testProductID() {
        XCTAssertEqual(Store.productID, "worth_pro_unlock")
    }
}
