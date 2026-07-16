import SwiftUI
import Charts

// MARK: - Net-worth headline

/// The big headline figure: current net worth, plus the change since the last snapshot.
struct NetWorthHeadline: View {
    let netWorth: Double
    let change: Double?

    var body: some View {
        VStack(spacing: 8) {
            Text("Net Worth")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(Money.wholeString(netWorth))
                .font(.system(size: 44, weight: .bold, design: .rounded))
                .foregroundStyle(.primary)
                .minimumScaleFactor(0.5)
                .lineLimit(1)
            if let change {
                HStack(spacing: 4) {
                    Image(systemName: change >= 0 ? "arrow.up.right" : "arrow.down.right")
                        .font(.caption.weight(.bold))
                    Text(Money.deltaString(change))
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(Money.deltaColor(change))
                .accessibilityLabel("Change since last snapshot \(Money.deltaString(change))")
            } else {
                Text("Save a snapshot to start your trend")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Assets / Liabilities split tiles

struct SplitTile: View {
    let title: String
    let amount: Double
    let symbol: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: symbol)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(Money.wholeString(amount))
                .font(.title3.weight(.bold))
                .foregroundStyle(.primary)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color.worthCard, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

// MARK: - Account row

struct AccountRow: View {
    let account: Account

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: account.category.symbol)
                .font(.body)
                .foregroundStyle(Color.worthAccent)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(account.name).font(.body)
                Text(account.category.label).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text((account.kind == .liability ? "−" : "") + Money.string(abs(account.balance)))
                .font(.body.weight(.medium))
                .foregroundStyle(account.kind == .liability ? Color.worthDown : .primary)
                .monospacedDigit()
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Category group header (live grouping)

struct CategoryHeader: View {
    let category: AccountCategory
    let amount: Double

    var body: some View {
        HStack {
            Label(category.label, systemImage: category.symbol)
                .font(.subheadline.weight(.semibold))
            Spacer()
            Text(Money.string(amount))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(amount < 0 ? Color.worthDown : .primary)
                .monospacedDigit()
        }
    }
}

// MARK: - Snapshot row

struct SnapshotRow: View {
    let snapshot: Snapshot
    /// Change in net worth vs. the previous (older) snapshot, if known.
    let change: Double?

    private static let dateFmt: DateFormatter = {
        let f = DateFormatter(); f.dateStyle = .medium; f.timeStyle = .none; return f
    }()

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(Money.wholeString(snapshot.netWorth))
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                Text(Self.dateFmt.string(from: snapshot.date))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if let change {
                Text(Money.deltaString(change))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Money.deltaColor(change))
                    .monospacedDigit()
            }
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Trend chart

/// A flat line+area chart of net worth over the snapshots. Single accent color, no gradients.
struct TrendChart: View {
    /// (date, netWorth) sorted ascending by date.
    let points: [(date: Date, value: Double)]

    var body: some View {
        Chart {
            ForEach(Array(points.enumerated()), id: \.offset) { _, p in
                LineMark(x: .value("Date", p.date), y: .value("Net worth", p.value))
                    .foregroundStyle(Color.worthAccent)
                    .interpolationMethod(.monotone)
                AreaMark(x: .value("Date", p.date), y: .value("Net worth", p.value))
                    .foregroundStyle(Color.worthAccent.opacity(0.12))
                    .interpolationMethod(.monotone)
                PointMark(x: .value("Date", p.date), y: .value("Net worth", p.value))
                    .foregroundStyle(Color.worthAccent)
                    .symbolSize(28)
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let v = value.as(Double.self) {
                        Text(Money.wholeString(v)).font(.caption2)
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.month(.abbreviated).day())
            }
        }
    }
}

// MARK: - Metric tile

struct MetricTile: View {
    let value: String
    let label: String
    var valueColor: Color = .worthAccent
    var body: some View {
        VStack(spacing: 4) {
            Text(value).font(.system(size: 26, weight: .bold, design: .rounded))
                .foregroundStyle(valueColor)
                .minimumScaleFactor(0.5)
                .lineLimit(1)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(Color.worthCard, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

// MARK: - Lock badge (Pro gating cue)

struct ProLockBadge: View {
    var body: some View {
        Image(systemName: "lock.fill")
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(.secondary)
            .accessibilityLabel("Pro feature")
    }
}

// MARK: - Share sheet (CSV export)

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}
