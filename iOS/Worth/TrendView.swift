import SwiftUI

/// Trend + snapshot history. Free users see a small chart from their most recent snapshots and a
/// limited history; Pro unlocks the full history, the complete trend, snapshot-to-snapshot deltas,
/// and CSV export. The data layer (AppModel) already prunes free history — this view re-checks
/// `store.isPro` only to decide what to *reveal*.
struct TrendView: View {
    @EnvironmentObject var appModel: AppModel
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    @State private var showPaywall = false
    @State private var shareCSV: String?
    @State private var showShare = false

    /// Snapshots the user may view (oldest→newest order for the chart/deltas).
    private var viewable: [Snapshot] {
        appModel.visibleSnapshots().sorted { $0.date < $1.date }
    }

    private var chartPoints: [(date: Date, value: Double)] {
        viewable.map { ($0.date, $0.netWorth) }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                WorthBackground()
                ScrollView {
                    VStack(spacing: 18) {
                        if viewable.isEmpty {
                            emptyState
                        } else {
                            chartCard
                            statsRow
                            historySection
                            if !store.isPro { proCallout }
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, 28)
                }
            }
            .navigationTitle("Trend")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Haptics.tap()
                        if let csv = appModel.exportSnapshotsCSV() {
                            shareCSV = csv; showShare = true
                        } else {
                            showPaywall = true
                        }
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .disabled(viewable.isEmpty)
                    .accessibilityLabel("Export snapshots")
                    .accessibilityIdentifier("export-csv")
                }
            }
            .tint(Color.worthAccent)
            .sheet(isPresented: $showPaywall) { PaywallView() }
            .sheet(isPresented: $showShare) {
                if let csv = shareCSV, let url = writeTempCSV(csv) {
                    ShareSheet(items: [url])
                }
            }
        }
    }

    // MARK: Chart

    private var chartCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Net worth over time").font(.headline)
            TrendChart(points: chartPoints)
                .frame(height: 200)
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(Color.worthCard, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .padding(.top, 6)
    }

    private var statsRow: some View {
        HStack(spacing: 12) {
            MetricTile(value: Money.wholeString(viewable.last?.netWorth ?? 0), label: "Latest")
            if let change = totalChange {
                MetricTile(value: Money.deltaString(change), label: "Since first",
                           valueColor: Money.deltaColor(change))
            }
            MetricTile(value: "\(appModel.snapshots.count)", label: "Snapshots")
        }
    }

    /// Change from the first viewable snapshot to the last.
    private var totalChange: Double? {
        guard let first = viewable.first, let last = viewable.last, viewable.count > 1 else { return nil }
        return last.netWorth - first.netWorth
    }

    // MARK: History (newest first, with per-snapshot deltas)

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("History").font(.headline)
                Spacer()
                if !store.isPro {
                    Label("Last \(AppModel.freeSnapshotLimit)", systemImage: "lock.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }

            let newestFirst = viewable.reversed().map { $0 }
            ForEach(Array(newestFirst.enumerated()), id: \.element.id) { idx, snap in
                // Delta vs. the chronologically previous snapshot.
                let olderIndex = idx + 1
                let change: Double? = {
                    guard olderIndex < newestFirst.count else { return nil }
                    // Deltas are a Pro feature; free users see the figures but not the per-step change.
                    guard store.isPro else { return nil }
                    return snap.netWorth - newestFirst[olderIndex].netWorth
                }()
                SnapshotRow(snapshot: snap, change: change)
                    .padding(.vertical, 4)
                if idx < newestFirst.count - 1 { Divider() }
            }
            .onDelete { _ in }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(Color.worthCard, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var proCallout: some View {
        Button {
            Haptics.tap(); showPaywall = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "sparkles")
                    .font(.title3).foregroundStyle(Color.worthAccent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Unlock Worth Pro").font(.headline).foregroundStyle(.primary)
                    Text("Full history, snapshot deltas & CSV export.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text(store.displayPrice).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            }
            .padding(16)
            .background(Color.worthCard, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "chart.xyaxis.line")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text("No snapshots yet").font(.headline)
            Text("Tap Save Snapshot on the home screen to start tracking your net worth over time.")
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .padding(28)
        .frame(maxWidth: .infinity)
        .background(Color.worthCard, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .padding(.top, 20)
    }

    private func writeTempCSV(_ csv: String) -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("worth-snapshots.csv")
        do {
            try csv.write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch { return nil }
    }
}
