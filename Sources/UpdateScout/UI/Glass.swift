import SwiftUI
import AppKit

/// The Glass look: a soft blue-violet backdrop with frosted cards and capsule
/// buttons. Every colour adapts to light and dark appearance.
enum Glass {
    static let radius: CGFloat = 16

    static let sky = adaptive(light: (0.72, 0.80, 1.00), dark: (0.10, 0.14, 0.32))
    static let lavender = adaptive(light: (0.84, 0.79, 0.97), dark: (0.17, 0.13, 0.33))
    static let dusk = adaptive(light: (0.96, 0.84, 0.92), dark: (0.24, 0.14, 0.30))
    static let glowA = adaptive(light: (1.00, 1.00, 1.00), dark: (0.30, 0.43, 1.00), alpha: (0.70, 0.35))
    static let glowB = adaptive(light: (0.62, 0.72, 1.00), dark: (0.55, 0.36, 1.00), alpha: (0.65, 0.30))
    /// Hairline around cards and capsules.
    static let rim = adaptive(light: (1, 1, 1), dark: (1, 1, 1), alpha: (0.65, 0.14))

    private static func adaptive(
        light: (CGFloat, CGFloat, CGFloat),
        dark: (CGFloat, CGFloat, CGFloat),
        alpha: (CGFloat, CGFloat) = (1, 1)
    ) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            let rgb = isDark ? dark : light
            return NSColor(srgbRed: rgb.0, green: rgb.1, blue: rgb.2, alpha: isDark ? alpha.1 : alpha.0)
        })
    }
}

/// Full-bleed gradient with two soft glows. Purely decorative.
struct GlassBackdrop: View {
    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let height = geometry.size.height
            ZStack {
                LinearGradient(colors: [Glass.sky, Glass.lavender, Glass.dusk],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle()
                    .fill(Glass.glowA)
                    .frame(width: width * 0.7, height: width * 0.7)
                    .position(x: width * 0.2, y: height * 0.05)
                    .blur(radius: width * 0.16)
                Circle()
                    .fill(Glass.glowB)
                    .frame(width: width * 0.6, height: width * 0.6)
                    .position(x: width * 0.92, y: height * 0.9)
                    .blur(radius: width * 0.16)
            }
        }
        .clipped()
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct GlassCard: ViewModifier {
    let radius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background(.ultraThinMaterial, in: shape)
            .overlay(shape.strokeBorder(Glass.rim, lineWidth: 1))
            .shadow(color: .black.opacity(0.08), radius: 14, y: 6)
    }
}

extension View {
    /// A frosted card with a light rim, as in the Glass design.
    func glassCard(radius: CGFloat = Glass.radius) -> some View {
        modifier(GlassCard(radius: radius))
    }
}

/// Capsule buttons. Prominent ones are filled with the accent colour.
struct GlassPillButtonStyle: ButtonStyle {
    enum Size { case small, regular }
    var prominent = false
    var size: Size = .regular

    func makeBody(configuration: Configuration) -> some View {
        GlassPill(label: configuration.label, isPressed: configuration.isPressed,
                  prominent: prominent, size: size)
    }
}

private struct GlassPill<Label: View>: View {
    let label: Label
    let isPressed: Bool
    let prominent: Bool
    let size: GlassPillButtonStyle.Size
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        label
            .font(size == .small ? .caption.weight(.semibold) : .callout.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, size == .small ? 10 : 16)
            .padding(.vertical, size == .small ? 4 : 7)
            .foregroundStyle(prominent ? Color.white : Color.accentColor)
            .background {
                if prominent {
                    Capsule().fill(Color.accentColor.gradient)
                } else {
                    Capsule().fill(.thinMaterial)
                }
            }
            .overlay(Capsule().strokeBorder(Glass.rim, lineWidth: 1))
            .shadow(color: prominent ? Color.accentColor.opacity(0.3) : .clear, radius: 6, y: 2)
            .opacity(isEnabled ? (isPressed ? 0.75 : 1) : 0.45)
            .contentShape(Capsule())
    }
}
