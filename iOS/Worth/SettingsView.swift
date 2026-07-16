import SwiftUI
import AuthenticationServices

struct SettingsView: View {
    @EnvironmentObject var appModel: AppModel
    @EnvironmentObject var store: Store
    @EnvironmentObject var account: AccountManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    @AppStorage("worth.theme") private var themeRaw = AppTheme.system.rawValue
    @AppStorage("worth.currency") private var currencyCode = ""

    @State private var showPaywall = false
    @State private var showDeleteConfirm = false
    @State private var showResetConfirm = false
    @State private var restoreMessage: String?

    private var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        return "Worth \(v)"
    }

    /// A small, curated list of common currencies plus the device default.
    private var currencyOptions: [String] {
        var set = ["USD", "EUR", "GBP", "CAD", "AUD", "JPY", "INR", "ILS", "CHF", "BRL", "MXN"]
        if let local = Locale.current.currency?.identifier, !set.contains(local) { set.insert(local, at: 0) }
        return set
    }

    var body: some View {
        NavigationStack {
            Form {
                proSection
                appearanceSection
                currencySection
                iCloudSection
                dataSection
                aboutSection
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
            .tint(Color.worthAccent)
            .sheet(isPresented: $showPaywall) { PaywallView() }
            .alert("Delete Account?", isPresented: $showDeleteConfirm) {
                Button("Delete", role: .destructive) {
                    appModel.deleteAllData()
                    account.deleteAccount()
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This permanently deletes your account and erases your accounts and snapshots on this device and from iCloud. This can't be undone.")
            }
            .alert("Erase all data?", isPresented: $showResetConfirm) {
                Button("Erase", role: .destructive) { appModel.deleteAllData() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Removes every account and snapshot from this device. This can't be undone.")
            }
        }
    }

    @ViewBuilder
    private var proSection: some View {
        Section {
            if store.isPro {
                HStack {
                    Label("Worth Pro", systemImage: "sparkles")
                    Spacer()
                    Text("Unlocked").foregroundStyle(.secondary)
                }
            } else {
                Button {
                    Haptics.tap(); showPaywall = true
                } label: {
                    HStack {
                        Label("Unlock Worth Pro", systemImage: "sparkles")
                        Spacer()
                        Text(store.displayPrice).foregroundStyle(.secondary)
                    }
                }
                Button("Restore Purchase") {
                    Task {
                        await store.restore()
                        restoreMessage = store.isPro ? "Restored." : "No previous purchase found."
                    }
                }
                if let restoreMessage {
                    Text(restoreMessage).font(.footnote).foregroundStyle(.secondary)
                }
            }
        } footer: {
            if !store.isPro {
                Text("One-time purchase. Unlimited snapshots, full trend, category deltas & CSV export.")
            }
        }
    }

    private var appearanceSection: some View {
        Section("Appearance") {
            Picker("Theme", selection: $themeRaw) {
                ForEach(AppTheme.allCases) { Text($0.label).tag($0.rawValue) }
            }
            .pickerStyle(.segmented)
        }
    }

    private var currencySection: some View {
        Section("Currency") {
            Picker("Currency", selection: Binding(
                get: { currencyCode.isEmpty ? (Locale.current.currency?.identifier ?? "USD") : currencyCode },
                set: { currencyCode = $0; appModel.refresh() }
            )) {
                ForEach(currencyOptions, id: \.self) { code in
                    Text(code).tag(code)
                }
            }
        }
    }

    @ViewBuilder
    private var iCloudSection: some View {
        Section {
            if account.isSignedIn {
                HStack {
                    Text("iCloud Sync")
                    Spacer()
                    Text(account.displayName.isEmpty ? "On" : account.displayName)
                        .foregroundStyle(.secondary)
                }
                Button("Sign Out", role: .destructive) { account.signOut() }
            } else {
                SignInWithAppleButton(.continue) { request in
                    account.configure(request)
                } onCompletion: { result in
                    account.handle(result)
                }
                .signInWithAppleButtonStyle(scheme == .dark ? .white : .black)
                .frame(height: 46)
                .clipShape(Capsule())
            }
        } header: {
            Text("Sync")
        } footer: {
            Text("Optional. Sign in with Apple to back up and sync your accounts across your devices via iCloud. Worth works fully without it.")
        }
    }

    private var dataSection: some View {
        Section("Data") {
            Button("Erase All Data", role: .destructive) { showResetConfirm = true }
            if account.isSignedIn {
                Button("Delete Account", role: .destructive) { showDeleteConfirm = true }
            }
        }
    }

    private var aboutSection: some View {
        Section {
            Link("Privacy Policy", destination: URL(string: "https://shimondeitel.github.io/worth-site/privacy.html")!)
        } footer: {
            Text(version).frame(maxWidth: .infinity, alignment: .center).padding(.top, 4)
        }
    }
}
