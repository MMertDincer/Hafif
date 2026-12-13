import SwiftUI

/// The two designs live here. On macOS 26+ (and design = automatic) surfaces use Liquid Glass;
/// otherwise they fall back to the classic translucent material look of macOS 14/15.
extension View {
    /// Glass design: the menu bar panel itself is already Liquid Glass on macOS 26, so cards inside it are
    /// drawn as light translucent layers with a glass-like edge. Real `.glassEffect` views are not used
    /// inside the panel: in the menu bar window they stopped every hover and tooltip from firing
    /// (the same code hovered fine in a normal window and in the classic design).
    @ViewBuilder
    func surface(cornerRadius: CGFloat = 14) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if Settings.shared.useGlass {
            self
                .background(shape.fill(.white.opacity(0.07)))
                .overlay(shape.strokeBorder(GlassEdge.gradient, lineWidth: 0.75).allowsHitTesting(false))
        } else {
            self
                .background(.regularMaterial, in: shape)
                .overlay(shape.strokeBorder(.primary.opacity(0.08), lineWidth: 0.5))
        }
    }

    @ViewBuilder
    func circleControl(tint: Color? = nil) -> some View {
        if Settings.shared.useGlass {
            self.frame(width: 28, height: 28)
                .background(Circle().fill((tint ?? .white).opacity(tint == nil ? 0.09 : 0.25)))
                .overlay(Circle().strokeBorder(GlassEdge.gradient, lineWidth: 0.75).allowsHitTesting(false))
        } else {
            self.frame(width: 26, height: 26)
                .background(Circle().fill((tint ?? .primary).opacity(tint == nil ? 0.08 : 0.2)))
        }
    }
}

/// Light catching the top edge and fading toward the bottom, like a Liquid Glass rim.
enum GlassEdge {
    static let gradient = LinearGradient(colors: [.white.opacity(0.35), .white.opacity(0.06), .white.opacity(0.14)],
                                         startPoint: .top, endPoint: .bottom)
}

/// Subtle hover feedback for custom buttons: a soft highlight plus a tiny lift, animated.
struct HoverHighlight<S: Shape>: ViewModifier {
    let shape: S
    var scale: CGFloat = 1.06
    @State private var hovering = false
    @Environment(\.isEnabled) private var enabled

    func body(content: Content) -> some View {
        content
            .overlay(shape.fill(.primary.opacity(hovering && enabled ? 0.12 : 0)).allowsHitTesting(false))
            .scaleEffect(hovering && enabled ? scale : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: hovering)
            .onHover { hovering = $0 }
    }
}

extension View {
    func hoverHighlight<S: Shape>(_ shape: S, scale: CGFloat = 1.06) -> some View {
        modifier(HoverHighlight(shape: shape, scale: scale))
    }
}

/// Where a tooltip bubble appears relative to its button.
enum TipPlacement { case above, aboveTrailing, below }

/// Custom tooltip: SwiftUI's `.help()` does not show inside menu bar panels, so we draw our own bubble
/// after the pointer rests on the control for half a second.
struct Tooltip: ViewModifier {
    let text: String
    var placement: TipPlacement = .above
    @State private var visible = false
    @State private var pending: DispatchWorkItem?

    func body(content: Content) -> some View {
        content
            .overlay(alignment: alignment) {
                if visible && !text.isEmpty {
                    Text(text)
                        .font(.caption)
                        .foregroundStyle(.primary)
                        .fixedSize()
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        // A solid fill, not a material: adding a material view inside the glass menu bar window
                        // made the whole panel's glass turn more transparent while the bubble was shown.
                        .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(.primary.opacity(0.12), lineWidth: 0.5))
                        .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
                        .offset(y: placement == .below ? Self.buttonHeight + Self.gap : -(Self.bubbleHeight + Self.gap))
                        .transition(.opacity.combined(with: .scale(scale: 0.92)))
                        .allowsHitTesting(false)
                }
            }
            .zIndex(visible ? 10 : 0)
            .onHover { inside in
                pending?.cancel()
                if inside {
                    let work = DispatchWorkItem { withAnimation(.easeOut(duration: 0.15)) { visible = true } }
                    pending = work
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
                } else {
                    withAnimation(.easeOut(duration: 0.1)) { visible = false }
                }
            }
            .onDisappear { pending?.cancel(); visible = false }
    }

    private static let buttonHeight: CGFloat = 28
    private static let bubbleHeight: CGFloat = 23   // caption line + 2×4 pt padding
    private static let gap: CGFloat = 6

    private var alignment: Alignment {
        switch placement {
        case .above: .top
        case .aboveTrailing: .topTrailing
        case .below: .topLeading
        }
    }
}

extension View {
    func tooltip(_ text: String, placement: TipPlacement = .above) -> some View {
        modifier(Tooltip(text: text, placement: placement))
    }
}

/// Plain icon button used across the panel.
struct IconButton: View {
    let systemName: String
    var tint: Color? = nil
    var help: String = ""
    var tip: TipPlacement = .above
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tint ?? .primary)
                .circleControl()
                .contentShape(Circle())
                .hoverHighlight(Circle(), scale: 1.1)
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .tooltip(help, placement: tip)
    }
}

/// Capsule-shaped text button (e.g. "All apps", "Settings").
struct PillButton: View {
    let title: String
    var leadingIcon: String? = nil
    var trailingIcon: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let leadingIcon { Image(systemName: leadingIcon) }
                Text(title)
                if let trailingIcon { Image(systemName: trailingIcon).font(.caption2.weight(.bold)) }
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.primary)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .contentShape(Capsule())
            .surface(cornerRadius: 14)
            .hoverHighlight(Capsule(), scale: 1.04)
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
    }
}

extension MemoryPressure {
    var color: Color {
        switch self {
        case .normal: .green
        case .warning: .orange
        case .critical: .red
        }
    }
    var nsColor: NSColor {
        switch self {
        case .normal: .systemGreen
        case .warning: .systemOrange
        case .critical: .systemRed
        }
    }
    var label: String {
        switch self {
        case .normal: t("pressure.normal")
        case .warning: t("pressure.warning")
        case .critical: t("pressure.critical")
        }
    }
}

struct Ring: View {
    let fraction: Double
    let color: Color
    var lineWidth: CGFloat = 9

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.18), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(color.gradient, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration: 0.6), value: fraction)
            Text(L10n.percent(fraction))
                .font(.system(size: 19, weight: .semibold, design: .rounded))
                .monospacedDigit()
        }
    }
}

struct UsageBar: View {
    let fraction: Double
    var color: Color = .accentColor

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.primary.opacity(0.08))
                Capsule().fill(color.gradient)
                    .frame(width: max(4, geo.size.width * min(1, fraction)))
            }
        }
        .frame(height: 4)
    }
}
