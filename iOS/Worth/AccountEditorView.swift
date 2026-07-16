import SwiftUI

/// Add or edit a single asset/liability. `account == nil` means "add new".
struct AccountEditorView: View {
    @EnvironmentObject var appModel: AppModel
    @Environment(\.dismiss) private var dismiss

    let account: Account?

    @State private var name: String = ""
    @State private var kind: AccountKind = .asset
    @State private var category: AccountCategory = .cash
    @State private var amountText: String = ""
    @State private var showDeleteConfirm = false

    private var isEditing: Bool { account != nil }

    private var parsedAmount: Double {
        // Accept grouping separators / currency symbols the user might paste.
        let cleaned = amountText
            .replacingOccurrences(of: ",", with: "")
            .filter { "0123456789.".contains($0) }
        return Double(cleaned) ?? 0
    }

    private var canSave: Bool { parsedAmount > 0 }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Type", selection: $kind) {
                        ForEach(AccountKind.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: kind) { _, newKind in
                        // Keep the category valid for the chosen kind.
                        if category.kind != newKind {
                            category = AccountCategory.categories(for: newKind).first ?? .other
                        }
                    }

                    Picker("Category", selection: $category) {
                        ForEach(AccountCategory.categories(for: kind)) { cat in
                            Label(cat.label, systemImage: cat.symbol).tag(cat)
                        }
                    }
                }

                Section("Details") {
                    TextField("Name (e.g. Checking)", text: $name)
                        .textInputAutocapitalization(.words)
                    HStack {
                        Text(Money.currencyCode)
                            .foregroundStyle(.secondary)
                        TextField("Amount", text: $amountText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .accessibilityIdentifier("amount-field")
                    }
                }

                if isEditing {
                    Section {
                        Button("Delete Account", role: .destructive) {
                            showDeleteConfirm = true
                        }
                    }
                }
            }
            .navigationTitle(isEditing ? "Edit Account" : "Add Account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") { save() }
                        .disabled(!canSave)
                        .accessibilityIdentifier("save-account")
                }
            }
            .tint(Color.worthAccent)
            .alert("Delete this account?", isPresented: $showDeleteConfirm) {
                Button("Delete", role: .destructive) {
                    if let account { appModel.deleteAccount(account) }
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            }
            .onAppear(perform: load)
        }
    }

    private func load() {
        guard let account else { return }
        name = account.name
        kind = account.kind
        category = account.category
        amountText = String(format: "%.2f", abs(account.balance))
    }

    private func save() {
        guard canSave else { return }
        Haptics.success()
        if let account {
            appModel.updateAccount(account, name: name, kind: kind,
                                   category: category, balance: parsedAmount)
        } else {
            appModel.addAccount(name: name, kind: kind, category: category, balance: parsedAmount)
        }
        dismiss()
    }
}
