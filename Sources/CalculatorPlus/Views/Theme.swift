import SwiftUI

/// Palette echoing the traditional macOS Calculator, adapted for Liquid Glass.
enum Theme {
    static let operatorOrange = Color(red: 1.0, green: 0.62, blue: 0.04)
    static let digitKey = Color(white: 0.30)
    static let functionKey = Color(white: 0.45)
    static let utilityKey = Color(white: 0.38)
    static let displayText = Color.white
    static let canvasBackground = Color(red: 0.070, green: 0.070, blue: 0.086)
}

enum KeyStyle {
    case digit, function, utility, op, opActive

    var tint: Color {
        switch self {
        case .digit: return Theme.digitKey
        case .function: return Theme.functionKey
        case .utility: return Theme.utilityKey
        case .op, .opActive: return Theme.operatorOrange
        }
    }

    var textColor: Color {
        switch self {
        case .opActive: return Theme.operatorOrange
        default: return .white
        }
    }
}

/// A Liquid Glass calculator key.
struct CalcKeyButton: View {
    let label: String
    var style: KeyStyle = .digit
    var textSize: Double = 20
    var isActive: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: textSize, weight: style == .op ? .medium : .regular))
                .foregroundStyle(isActive ? Color.black : style.textColor)
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .padding(.horizontal, 2)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(.rect)
        }
        .buttonStyle(KeyPressStyle(tint: isActive ? .white : style.tint))
        .accessibilityLabel(label)
    }
}

/// Rounded-rect glass key with press feedback.
struct KeyPressStyle: ButtonStyle {
    let tint: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(tint.opacity(configuration.isPressed ? 1.0 : 0.82))
            )
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 10))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}

/// Small translucent chip used for overlays (coordinates readout, hints).
struct GlassChip: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .glassEffect(.regular, in: .capsule)
    }
}

extension View {
    func glassChip() -> some View { modifier(GlassChip()) }
}
