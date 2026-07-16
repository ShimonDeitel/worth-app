import SwiftUI

struct HomeView: View {
    var forceScreen: String?

    @EnvironmentObject var appModel: AppModel
    @EnvironmentObject var store: Store

    @State private var showSettings = false
    @State private var showTrend = false
    @State private var showPaywall = false
    @State private var showAddAccount = false
    @State private var editingAccount: Account?
    @State private var snapshotToast: String?

    private var grouped: [CategoryAmount] { appModel.liveBreakdown() }

    var body: some View {
        NavigationStack {
            ZStack {
                WorthBackground()
                ScrollView {
                    VStack(spacing: 18) {
                        headlineCard
                        splitRow
                        if appModel.accounts.isEmpty {
                            emptyState
                        } else {
                            accountsSection
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, 28)
                }
                if let snapshotToast { toast(snapshotToast) }
            }
            .navigationTitle("Worth")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { Haptics.tap(); showTrend = true } label: {
                        Image(systemName: "chart.xyaxis.line")
                    }
                    .accessibilityLabel("Trend and snapshots")
                    .accessibilityIdentifier("open-trend")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { Haptics.tap(); showSettings = true } label: {
                        Image(systemName: "gearshape.fill")
                    }
                    .accessibilityLabel("Settings")
                    .accessibilityIdentifier("open-settings")
                }
            }
            .tint(Color.worthAccent)
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .sheet(isPresented: $showTrend) { TrendView() }
        .sheet(isPresented: $showPaywall) { PaywallView() }
        .sheet(isPresented: $showAddAccount) { AccountEditorView(account: nil) }
        .sheet(item: $editingAccount) { acc in AccountEditorView(account: acc) }
        .onAppear { appModel.refresh(); applyForceScreen() }
    }

    // MARK: Headline

    private var headlineCard: some View {
        VStack(spacing: 16) {
            NetWorthHeadline(netWorth: appModel.netWorth,
                             change: appModel.changeSinceLastSnapshot)
            Button {
                takeSnapshot()
            } label: {
                Label("Save Snapshot", systemImage: "camera.aperture")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 2)
            }
            .prominentButton()
            .disabled(!appModel.canTakeSnapshot)
            .accessibilityIdentifier("save-snapshot")
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background(Color.worthCard, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .padding(.top, 6)
    }

    private var splitRow: some View {
        HStack(spacing: 12) {
            SplitTile(title: "Assets", amount: appModel.totalAssets, symbol: "plus.circle")
            SplitTile(title: "Liabilities", amount: appModel.totalLiabilities, symbol: "minus.circle")
        }
    }

    // MARK: Accounts grouped by category

    private var accountsSection: some View {
        VStack(spacing: 14) {
            HStack {
                Text("Accounts").font(.headline)
                Spacer()
                Button {
                    Haptics.tap(); showAddAccount = true
                } label: {
                    Label("Add", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                }
                .accessibilityIdentifier("add-account")
                .accessibilityLabel("Add account")
            }

            ForEach(grouped) { ca in
                VStack(spacing: 8) {
                    CategoryHeader(category: ca.category, amount: ca.amount)
                    ForEach(appModel.accounts(in: ca.category)) { acc in
                        Button {
                            Haptics.tap(); editingAccount = acc
                        } label: {
                            AccountRow(account: acc)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(14)
                .background(Color.worthCard, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "tray")
                .font(.system(size: 40, weight: .regular))
                .foregroundStyle(.secondary)
            Text("No accounts yet")
                .font(.headline)
            Text("Add your first asset or liability to see your net worth.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button {
                Haptics.tap(); showAddAccount = true
            } label: {
                Label("Add Account", systemImage: "plus").frame(maxWidth: .infinity).padding(.vertical, 2)
            }
            .prominentButton()
            .accessibilityIdentifier("add-first-account")
        }
        .padding(28)
        .frame(maxWidth: .infinity)
        .background(Color.worthCard, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .padding(.top, 8)
    }

    // MARK: Snapshot

    private func takeSnapshot() {
        let willPrune = appModel.snapshotWouldPruneHistory
        guard appModel.takeSnapshot() != nil else { return }
        Haptics.success()
        withAnimation { snapshotToast = willPrune ? "Snapshot saved. Unlock Pro to keep full history." : "Snapshot saved." }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            withAnimation { snapshotToast = nil }
        }
    }

    private func toast(_ text: String) -> some View {
        VStack {
            Spacer()
            Text(text)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(Color.worthCard2, in: Capsule())
                .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
                .padding(.bottom, 28)
        }
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private func applyForceScreen() {
        guard let s = forceScreen else { return }
        switch s {
        case "trend": showTrend = true
        case "settings": showSettings = true
        case "paywall": showPaywall = true
        case "add": showAddAccount = true
        default: break
        }
    }
}
