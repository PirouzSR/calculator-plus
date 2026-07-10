import Foundation

/// Formats evaluation results for display (pretty, with grouping and
/// superscript scientific notation) and for re-use in expressions (plain).
enum ResultFormatter {
    struct Options: Sendable {
        var maxSignificantDigits: Int = 12
        var usesGrouping: Bool = true

        init(maxSignificantDigits: Int = 12, usesGrouping: Bool = true) {
            self.maxSignificantDigits = min(max(maxSignificantDigits, 4), 15)
            self.usesGrouping = usesGrouping
        }
    }

    private static let superscripts: [Character: Character] = [
        "0": "⁰", "1": "¹", "2": "²", "3": "³", "4": "⁴",
        "5": "⁵", "6": "⁶", "7": "⁷", "8": "⁸", "9": "⁹", "-": "⁻",
    ]

    /// Human-friendly display string, e.g. "1,234.5", "3.14159265359", "1.2×10¹⁵".
    static func pretty(_ value: Double, options: Options = Options()) -> String {
        if value.isNaN { return "Undefined" }
        if value.isInfinite { return value > 0 ? "∞" : "−∞" }
        if value == 0 { return "0" }

        let magnitude = value.magnitude
        if magnitude >= 1e13 || magnitude < 1e-7 {
            return scientific(value, significantDigits: min(options.maxSignificantDigits, 8))
        }

        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.usesSignificantDigits = true
        formatter.maximumSignificantDigits = options.maxSignificantDigits
        formatter.usesGroupingSeparator = options.usesGrouping
        formatter.locale = Locale.current
        var text = formatter.string(from: NSNumber(value: value)) ?? String(value)
        if text == "-0" { text = "0" }
        return text
    }

    /// Plain, lexer-compatible string (no grouping; uppercase E notation),
    /// suitable for inserting back into an expression or copying.
    static func plain(_ value: Double, options: Options = Options()) -> String {
        if value.isNaN { return "NaN" }
        if value.isInfinite { return value > 0 ? "∞" : "-∞" }

        var text = String(format: "%.\(options.maxSignificantDigits)g", value)
        // Normalize "1e+15" / "1e-07" → "1E15" / "1E-7".
        if let eIndex = text.firstIndex(where: { $0 == "e" || $0 == "E" }) {
            let mantissa = String(text[..<eIndex])
            var exponent = String(text[text.index(after: eIndex)...])
            exponent = exponent.replacingOccurrences(of: "+", with: "")
            while exponent.hasPrefix("0") && exponent.count > 1 { exponent.removeFirst() }
            while exponent.hasPrefix("-0") && exponent.count > 2 {
                exponent = "-" + exponent.dropFirst(2)
            }
            text = mantissa + "E" + exponent
        }
        if text == "-0" { text = "0" }
        return text
    }

    private static func scientific(_ value: Double, significantDigits: Int) -> String {
        var exponent = Int(floor(log10(value.magnitude)))
        var mantissa = value / pow(10, Double(exponent))
        // Guard against log10 rounding at power-of-ten boundaries.
        if mantissa.magnitude >= 10 { mantissa /= 10; exponent += 1 }
        if mantissa.magnitude < 1 { mantissa *= 10; exponent -= 1 }

        var mantissaText = String(format: "%.\(max(significantDigits - 1, 1))f", mantissa)
        while mantissaText.contains("."), mantissaText.hasSuffix("0") || mantissaText.hasSuffix(".") {
            mantissaText.removeLast()
        }
        mantissaText = mantissaText.replacingOccurrences(of: "-", with: "−")
        let exponentText = String(exponent).map { superscripts[$0] ?? $0 }
        return "\(mantissaText)×10\(String(exponentText))"
    }
}
