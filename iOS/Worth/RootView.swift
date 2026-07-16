import SwiftUI

/// Root. Per App Review 5.1.1(v), the main screen appears immediately with ZERO login.
/// Sign in with Apple is offered only as an opt-in in Settings (for iCloud sync), never a gate.
struct RootView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var appModel: AppModel
    @AppStorage("worth.theme") private var themeRaw = AppTheme.system.rawValue
    @AppStorage("worth.onboarded") private var onboarded = false

    @State private var forceScreen: String?

    private var theme: AppTheme { AppTheme(rawValue: themeRaw) ?? .system }

    var body: some View {
        Group {
            if onboarded {
                HomeView(forceScreen: forceScreen)
            } else {
                // A lightweight one-screen intro. Tapping "Get Started" routes straight to Home —
                // there is NO auth gate; onboarding is purely informational.
                OnboardingView(onStart: { onboarded = true })
            }
        }
        .preferredColorScheme(theme.colorScheme)
        .onChange(of: store.isPro) { _, _ in appModel.refresh() }
        .onAppear {
            #if DEBUG
            let env = ProcessInfo.processInfo.environment
            if env["WORTH_SKIP_ONBOARD"] == "1" { onboarded = true }
            forceScreen = env["WORTH_SCREEN"]
            #endif
        }
    }
}
