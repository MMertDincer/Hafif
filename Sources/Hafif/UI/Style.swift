import SwiftUI

/// The two designs live here. On macOS 26+ (and design = automatic) surfaces use Liquid Glass;
/// otherwise they fall back to the classic translucent material look of macOS 14/15.
extension View {
    @ViewBuilder
    func surface(cornerRadius: CGFloat = 14) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if Settings.shared.useGlass, #available(macOS 26, *) {
            self.glassEffect(.regular, in: shape)
        } else {
            self
                .background(.regularMaterial, in: shape)
                .overlay(shape.strokeBorder(.primary.opacity(0.08), lineWidth: 0.5))
        }
    }

    @ViewBuilder
    func circleControl(tint: Color? = nil) -> some View {
        if Settings.shared.useGlass, #available(macOS 26, *) {
            self.frame(width: 28, height: 28)
                .glassEffect(.regular.tint(tint).interactive(), in: Circle())
        } else {
            self.frame(width: 26, height: 26)
                .background(Circle().fill((tint ?? .primary).opacity(tint == nil ? 0.08 : 0.2)))
        }
    }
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

/// Plain icon button used across the panel.
struct IconButton: View {
    let systemName: String
    var tint: Color? = nil
    var help: String = ""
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
        .help(help)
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
