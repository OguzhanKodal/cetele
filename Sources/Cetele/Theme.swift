import SwiftUI

enum Theme {
    static let gap: CGFloat = 8
    static let cardPadding: CGFloat = 16
    static let margin: CGFloat = 24
    static let cardRadius: CGFloat = 17
    static let tileRadius: CGFloat = 10
    static let sideWidth: CGFloat = 300

    static func canvas(_ scheme: ColorScheme) -> Color {
        Color(hex: scheme == .dark ? 0x1C1C1E : 0xF7F6F3)
    }

    static func surface(_ scheme: ColorScheme) -> Color {
        Color(hex: scheme == .dark ? 0x252527 : 0xFFFFFF)
    }

    static func muted(_ scheme: ColorScheme) -> Color {
        Color(hex: scheme == .dark ? 0xAEADB6 : 0x62636F)
    }

    static func separator(_ scheme: ColorScheme) -> Color {
        .primary.opacity(scheme == .dark ? 0.12 : 0.09)
    }

    static func accent(_ scheme: ColorScheme) -> Color { GoalColor.indigo.tint(scheme) }

    static func title(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }

    static func number(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        title(size, weight: weight).monospacedDigit()
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 255) / 255,
                  green: Double((hex >> 8) & 255) / 255,
                  blue: Double(hex & 255) / 255)
    }
}

extension GoalColor {
    func tint(_ scheme: ColorScheme) -> Color {
        let pair: (UInt32, UInt32) = switch self {
        case .blue: (0x245BAC, 0x85B6FF)
        case .indigo: (0x5345B3, 0xB0A7FF)
        case .purple: (0x763DA5, 0xD1A3FA)
        case .pink: (0xA73369, 0xFA9AC6)
        case .red: (0xAD393F, 0xFF9897)
        case .orange: (0xA34B1E, 0xFFA97B)
        case .amber: (0x8A5907, 0xF4C16D)
        case .green: (0x237346, 0x80D6A0)
        case .teal: (0x087477, 0x79D9D5)
        case .mint: (0x22705A, 0x88DEC3)
        }
        return Color(hex: scheme == .dark ? pair.1 : pair.0)
    }
}

private struct CardSurface: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.cardRadius)
        content
            .background(Theme.surface(scheme), in: shape)
            .overlay { shape.strokeBorder(Theme.separator(scheme), lineWidth: 1).allowsHitTesting(false) }
            .shadow(color: .black.opacity(scheme == .dark ? 0 : 0.045), radius: 14, x: 0, y: 5)
    }
}

extension View {
    func plannerCard() -> some View { modifier(CardSurface()) }
}

struct PlannerButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var enabled
    var tint: Color? = nil
    var circle = false
    var emphasized = false

    func makeBody(configuration: Configuration) -> some View {
        let color = tint ?? Color.primary
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, circle ? 0 : 11)
            .frame(minWidth: circle ? 32 : 0, minHeight: 32)
            .foregroundStyle(color.opacity(enabled ? 1 : 0.40))
            .background(color.opacity(!enabled ? 0.055 : configuration.isPressed ? 0.22 : emphasized ? 0.13 : 0.055),
                        in: Capsule())
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.snappy(duration: 0.2), value: configuration.isPressed)
    }
}

struct GoalBadge: View {
    @Environment(\.colorScheme) private var scheme
    let goal: Goal
    var size: CGFloat = 34

    var body: some View {
        let tint = goal.displayColor.tint(scheme)
        Image(systemName: goal.displayIcon)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(tint.opacity(0.13), in: .rect(cornerRadius: size * 0.29))
            .accessibilityHidden(true)
    }
}

struct ProgressRing: View {
    let fraction: Double
    let tint: Color
    var size: CGFloat = 18
    var width: CGFloat = 2

    private var progress: Double { min(1, max(0, fraction)) }

    var body: some View {
        ZStack {
            Circle().fill(tint.opacity(progress >= 1 ? 0.25 : 0))
            Circle().strokeBorder(tint.opacity(0.21), lineWidth: width)
            if progress > 0 {
                Circle().inset(by: width / 2)
                    .trim(from: 0, to: progress)
                    .stroke(tint, style: StrokeStyle(lineWidth: width, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
        .frame(width: size, height: size)
        .animation(.snappy, value: progress)
        .accessibilityHidden(true)
    }
}

struct StatisticsLinkStyle: ButtonStyle {
    let tint: Color
    var emphasized = false

    func makeBody(configuration: Configuration) -> some View {
        StatisticsLinkLabel(configuration: configuration, tint: tint, emphasized: emphasized)
    }
}

private struct StatisticsLinkLabel: View {
    let configuration: ButtonStyleConfiguration
    let tint: Color
    let emphasized: Bool
    @State private var hovered = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.tileRadius)
        configuration.label
            .background(tint.opacity(configuration.isPressed ? 0.20 : hovered ? 0.12 : emphasized ? 0.07 : 0),
                        in: shape)
            .contentShape(shape)
            .onHover { isOver in
                guard hovered != isOver else { return }
                hovered = isOver
                if isOver { NSCursor.pointingHand.push() } else { NSCursor.pop() }
            }
            .onDisappear {
                if hovered {
                    hovered = false
                    NSCursor.pop()
                }
            }
            .animation(.easeOut(duration: 0.15), value: hovered)
    }
}
