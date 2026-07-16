import SwiftUI

/// First launch. A single informational screen — no login, no gate. "Get Started" goes straight
/// to Home (App Review 5.1.1(v)). iCloud sync via Sign in with Apple is offered later, in Settings.
struct OnboardingView: View {
    var onStart: () -> Void

    private let points: [(String, String, String)] = [
        ("list.bullet.rectangle", "Add your accounts", "Cash, investments, property, loans — assets and liabilities."),
        ("equal.circle", "See your net worth", "Worth adds it all up the moment you type a number."),
        ("chart.xyaxis.line", "Track the trend", "Save a snapshot anytime and watch your net worth climb.")
    ]

    var body: some View {
        ZStack {
            WorthBackground()
            VStack(spacing: 0) {
                Spacer(minLength: 24)

                VStack(spacing: 14) {
                    Image(systemName: "chart.pie.fill")
                        .font(.system(size: 56, weight: .semibold))
                        .foregroundStyle(Color.worthAccent)
                    Text("Worth")
                        .font(.system(size: 44, weight: .bold, design: .rounded))
                    Text("Your whole financial picture,\nin one number you control.")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }

                Spacer(minLength: 28)

                VStack(alignment: .leading, spacing: 18) {
                    ForEach(points, id: \.0) { item in
                        HStack(alignment: .top, spacing: 14) {
                            Image(systemName: item.0)
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(Color.worthAccent)
                                .frame(width: 30)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.1).font(.headline)
                                Text(item.2).font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                }
                .worthCard()
                .padding(.horizontal, 24)

                Spacer(minLength: 28)

                VStack(spacing: 12) {
                    Button {
                        Haptics.tap(); onStart()
                    } label: {
                        Text("Get Started").frame(maxWidth: .infinity).padding(.vertical, 4)
                    }
                    .prominentButton()
                    .accessibilityIdentifier("get-started")

                    Text("No account needed. Your numbers stay on your device.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 24)

                Spacer().frame(height: 24)
            }
            .padding()
        }
    }
}
