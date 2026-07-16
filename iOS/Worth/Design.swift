import SwiftUI
import UIKit

// MARK: - Minimalist, Apple-native color system
// Flat surfaces, system semantic colors (so Light AND Dark both look right),
// a single Apple-blue accent. No gradients.

extension Color {
    static let worthAccent = Color(hex: "#007AFF")          // the single accent
    static let worthCard = Color(uiColor: .secondarySystemBackground)
    static let worthCard2 = Color(uiColor: .tertiarySystemBackground)
    static let worthField = Color(uiColor: .tertiarySystemFill)
    static let worthHair = Color(uiColor: .separator)

    /// Up/down/flat semantics for deltas. Uses system green/red so both modes read correctly;
    /// these are the only non-accent colors and are reserved for signed financial deltas.
    static let worthUp = Color(uiColor: .systemGreen)
    static let worthDown = Color(uiColor: .systemRed)
}

// MARK: - Flat surfaces (cards / pills / buttons)

extension View {
    func worthCard(cornerRadius: CGFloat = 20) -> some View {
        self.padding(16)
            .background(Color.worthCard, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }

    func worthPill() -> some View {
        self.padding(.horizontal, 14).padding(.vertical, 8)
            .background(Color.worthCard, in: Capsule())
    }

    /// Primary action — a clean, flat Apple-blue filled capsule.
    func prominentButton() -> some View { self.buttonStyle(FilledAccentButtonStyle()) }
    /// Secondary action — flat tinted capsule.
    func softButton() -> some View { self.buttonStyle(SoftButtonStyle()) }
}

struct FilledAccentButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.vertical, 13)
            .padding(.horizontal, 22)
            .background(Color.worthAccent, in: Capsule())
            .opacity(configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

struct SoftButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.weight(.medium))
            .foregroundStyle(Color.worthAccent)
            .padding(.vertical, 12)
            .padding(.horizontal, 18)
            .background(Color.worthCard, in: Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

// MARK: - Background (flat, adapts to light/dark)

struct WorthBackground: View {
    var body: some View { Color(uiColor: .systemBackground).ignoresSafeArea() }
}

// MARK: - Haptics

enum Haptics {
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func soft() { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
}

// MARK: - Theme

enum AppTheme: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

// MARK: - Money formatting

enum Money {
    /// The user's chosen ISO currency code (defaults to the device locale's currency).
    static var currencyCode: String {
        let stored = UserDefaults.standard.string(forKey: "worth.currency")
        if let stored, !stored.isEmpty { return stored }
        return Locale.current.currency?.identifier ?? "USD"
    }

    private static func formatter(fraction: Int) -> NumberFormatter {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.currencyCode = currencyCode
        f.maximumFractionDigits = fraction
        f.minimumFractionDigits = fraction
        return f
    }

    /// Full precision, e.g. "$12,340.50".
    static func string(_ value: Double) -> String {
        formatter(fraction: 2).string(from: NSNumber(value: value)) ?? "\(value)"
    }

    /// Whole-number, compact-ish, e.g. "$12,341" — used for big headline figures.
    static func wholeString(_ value: Double) -> String {
        formatter(fraction: 0).string(from: NSNumber(value: value)) ?? "\(Int(value))"
    }

    /// Signed delta with explicit + / − prefix, e.g. "+$1,200" or "−$300".
    static func deltaString(_ value: Double, whole: Bool = true) -> String {
        let mag = abs(value)
        let body = whole ? wholeString(mag) : string(mag)
        if value > 0 { return "+\(body)" }
        if value < 0 { return "−\(body)" }
        return body
    }

    /// Color for a signed delta (up = green, down = red, flat = secondary).
    static func deltaColor(_ value: Double) -> Color {
        if value > 0 { return .worthUp }
        if value < 0 { return .worthDown }
        return .secondary
    }
}
