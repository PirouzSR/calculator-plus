import SwiftUI

/// Declarative description of one calculator key.
struct KeySpec: Identifiable {
    let id: String
    let label: @MainActor (CalculatorViewModel) -> String
    let style: KeyStyle
    var span: Int = 1
    var textSize: Double = 20
    var isActive: @MainActor (CalculatorViewModel) -> Bool = { _ in false }
    let action: @MainActor (CalculatorViewModel) -> Void

    init(_ label: @escaping @MainActor (CalculatorViewModel) -> String,
         id: String,
         style: KeyStyle,
         span: Int = 1,
         textSize: Double = 20,
         isActive: @escaping @MainActor (CalculatorViewModel) -> Bool = { _ in false },
         action: @escaping @MainActor (CalculatorViewModel) -> Void) {
        self.label = label
        self.id = id
        self.style = style
        self.span = span
        self.textSize = textSize
        self.isActive = isActive
        self.action = action
    }

    init(_ label: String,
         style: KeyStyle,
         span: Int = 1,
         textSize: Double = 20,
         insert: String) {
        self.init({ _ in label }, id: label, style: style, span: span, textSize: textSize,
                  action: { $0.insert(insert) })
    }

    init(_ label: String,
         style: KeyStyle,
         span: Int = 1,
         textSize: Double = 20,
         action: @escaping @MainActor (CalculatorViewModel) -> Void) {
        self.init({ _ in label }, id: label, style: style, span: span, textSize: textSize, action: action)
    }
}

enum KeypadLayout {
    @MainActor static let basicRows: [[KeySpec]] = [
        [
            KeySpec({ $0.clearButtonShowsAC ? "AC" : "C" }, id: "clear", style: .function,
                    action: { $0.clear() }),
            KeySpec("⁺⁄₋", style: .function, action: { $0.toggleSign() }),
            KeySpec("%", style: .function, insert: "%"),
            KeySpec("÷", style: .op, textSize: 24, insert: "÷"),
        ],
        [
            KeySpec("7", style: .digit, insert: "7"),
            KeySpec("8", style: .digit, insert: "8"),
            KeySpec("9", style: .digit, insert: "9"),
            KeySpec("×", style: .op, textSize: 24, insert: "×"),
        ],
        [
            KeySpec("4", style: .digit, insert: "4"),
            KeySpec("5", style: .digit, insert: "5"),
            KeySpec("6", style: .digit, insert: "6"),
            KeySpec("−", style: .op, textSize: 24, insert: "−"),
        ],
        [
            KeySpec("1", style: .digit, insert: "1"),
            KeySpec("2", style: .digit, insert: "2"),
            KeySpec("3", style: .digit, insert: "3"),
            KeySpec("+", style: .op, textSize: 24, insert: "+"),
        ],
        [
            KeySpec("0", style: .digit, span: 2, insert: "0"),
            KeySpec(".", style: .digit, insert: "."),
            KeySpec("=", style: .op, textSize: 24, action: { $0.equals() }),
        ],
    ]

    @MainActor static let scientificRows: [[KeySpec]] = [
        [
            KeySpec("(", style: .utility, insert: "("),
            KeySpec(")", style: .utility, insert: ")"),
            KeySpec("mc", style: .utility, textSize: 16, action: { $0.memoryClear() }),
            KeySpec("m+", style: .utility, textSize: 16, action: { $0.memoryAdd() }),
            KeySpec("m−", style: .utility, textSize: 16, action: { $0.memorySubtract() }),
            KeySpec({ _ in "mr" }, id: "mr", style: .utility, textSize: 16,
                    isActive: { $0.hasMemory }, action: { $0.memoryRecall() }),
        ],
        [
            KeySpec({ _ in "2nd" }, id: "2nd", style: .utility, textSize: 16,
                    isActive: { $0.isSecondActive },
                    action: { $0.isSecondActive.toggle() }),
            KeySpec("x²", style: .utility, textSize: 17, insert: "^2"),
            KeySpec("x³", style: .utility, textSize: 17, insert: "^3"),
            KeySpec("xʸ", style: .utility, textSize: 17, insert: "^("),
            KeySpec("eˣ", style: .utility, textSize: 17, insert: "e^("),
            KeySpec({ $0.isSecondActive ? "2ˣ" : "10ˣ" }, id: "10^x", style: .utility, textSize: 17,
                    action: { $0.insert($0.isSecondActive ? "2^(" : "10^(") }),
        ],
        [
            KeySpec("¹⁄ₓ", style: .utility, textSize: 17, insert: "^(-1)"),
            KeySpec("²√x", style: .utility, textSize: 16, insert: "√("),
            KeySpec("³√x", style: .utility, textSize: 16, insert: "∛("),
            KeySpec("ʸ√x", style: .utility, textSize: 16, insert: "root("),
            KeySpec({ $0.isSecondActive ? "log₂" : "ln" }, id: "ln", style: .utility, textSize: 17,
                    action: { $0.insert($0.isSecondActive ? "log2(" : "ln(") }),
            KeySpec("log₁₀", style: .utility, textSize: 15, insert: "log("),
        ],
        [
            KeySpec("x!", style: .utility, textSize: 17, insert: "!"),
            KeySpec({ $0.isSecondActive ? "sin⁻¹" : "sin" }, id: "sin", style: .utility, textSize: 16,
                    action: { $0.insert($0.isSecondActive ? "asin(" : "sin(") }),
            KeySpec({ $0.isSecondActive ? "cos⁻¹" : "cos" }, id: "cos", style: .utility, textSize: 16,
                    action: { $0.insert($0.isSecondActive ? "acos(" : "cos(") }),
            KeySpec({ $0.isSecondActive ? "tan⁻¹" : "tan" }, id: "tan", style: .utility, textSize: 16,
                    action: { $0.insert($0.isSecondActive ? "atan(" : "tan(") }),
            KeySpec("e", style: .utility, textSize: 17, insert: "e"),
            KeySpec("EE", style: .utility, textSize: 15, insert: "E"),
        ],
        [
            KeySpec({ $0.angleMode == .degrees ? "Rad" : "Deg" }, id: "angle", style: .utility, textSize: 16,
                    action: { $0.angleMode = $0.angleMode == .degrees ? .radians : .degrees }),
            KeySpec({ $0.isSecondActive ? "sinh⁻¹" : "sinh" }, id: "sinh", style: .utility, textSize: 14,
                    action: { $0.insert($0.isSecondActive ? "asinh(" : "sinh(") }),
            KeySpec({ $0.isSecondActive ? "cosh⁻¹" : "cosh" }, id: "cosh", style: .utility, textSize: 14,
                    action: { $0.insert($0.isSecondActive ? "acosh(" : "cosh(") }),
            KeySpec({ $0.isSecondActive ? "tanh⁻¹" : "tanh" }, id: "tanh", style: .utility, textSize: 14,
                    action: { $0.insert($0.isSecondActive ? "atanh(" : "tanh(") }),
            KeySpec("π", style: .utility, textSize: 18, insert: "π"),
            KeySpec("Rand", style: .utility, textSize: 14, insert: "rand()"),
        ],
    ]
}

/// The keypad grid for Basic and Scientific modes.
struct KeypadView: View {
    var model: CalculatorViewModel
    var scientific: Bool

    private let spacing: CGFloat = 2

    var body: some View {
        GlassEffectContainer(spacing: spacing) {
            Grid(horizontalSpacing: spacing, verticalSpacing: spacing) {
                ForEach(0..<5) { rowIndex in
                    GridRow {
                        if scientific {
                            keys(KeypadLayout.scientificRows[rowIndex])
                        }
                        keys(KeypadLayout.basicRows[rowIndex])
                    }
                }
            }
        }
        .background(KeyboardShortcutLayer(model: model))
    }

    @ViewBuilder
    private func keys(_ specs: [KeySpec]) -> some View {
        ForEach(specs) { spec in
            CalcKeyButton(label: spec.label(model),
                          style: spec.style,
                          textSize: spec.textSize,
                          isActive: spec.isActive(model)) {
                spec.action(model)
            }
            .gridCellColumns(spec.span)
        }
    }
}

/// Invisible buttons that give the keypad full hardware-keyboard support.
struct KeyboardShortcutLayer: View {
    var model: CalculatorViewModel

    var body: some View {
        ZStack {
            ForEach(["0", "1", "2", "3", "4", "5", "6", "7", "8", "9",
                     ".", "+", "-", "*", "/", "^", "(", ")", "%", "!", "e"], id: \.self) { key in
                shortcutButton(KeyEquivalent(Character(key))) { model.insert(key) }
            }
            shortcutButton("=") { model.equals() }
            shortcutButton(.return) { model.equals() }
            shortcutButton(.delete) { model.backspace() }
            shortcutButton(.escape) { model.clear() }
            shortcutButton("p") { model.insert("π") }
        }
        .frame(width: 0, height: 0)
        .opacity(0)
        .accessibilityHidden(true)
    }

    private func shortcutButton(_ key: KeyEquivalent, action: @escaping () -> Void) -> some View {
        Button(action: action) { EmptyView() }
            .keyboardShortcut(key, modifiers: [])
            .buttonStyle(.plain)
    }
}
