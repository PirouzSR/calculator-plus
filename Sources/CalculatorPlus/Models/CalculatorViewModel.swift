import SwiftUI
import Observation

/// Formatting preferences shared app-wide (edited in Settings).
enum FormatterSettings {
    static var options: ResultFormatter.Options {
        let defaults = UserDefaults.standard
        let digits = defaults.object(forKey: "maxSignificantDigits") as? Int ?? 12
        let grouping = defaults.object(forKey: "usesGrouping") as? Bool ?? true
        return ResultFormatter.Options(maxSignificantDigits: digits, usesGrouping: grouping)
    }
}

/// Drives the Basic and Scientific keypad modes: expression editing,
/// evaluation, memory, history, and angle mode.
@MainActor @Observable
final class CalculatorViewModel {
    struct HistoryEntry: Identifiable, Codable, Equatable {
        var id = UUID()
        var expression: String
        var resultPretty: String
        var resultPlain: String
        var date = Date()
    }

    var expression: String = ""
    var committedResult: String?
    var errorText: String?
    var isSecondActive = false
    var justEvaluated = false

    var angleMode: AngleMode {
        didSet { UserDefaults.standard.set(angleMode.rawValue, forKey: "angleMode") }
    }
    private(set) var memory: Double {
        didSet { UserDefaults.standard.set(memory, forKey: "calculatorMemory") }
    }
    private(set) var history: [HistoryEntry] {
        didSet { persistHistory() }
    }
    private var lastValue: Double?

    init() {
        let defaults = UserDefaults.standard
        angleMode = AngleMode(rawValue: defaults.string(forKey: "angleMode") ?? "") ?? .degrees
        memory = defaults.double(forKey: "calculatorMemory")
        if let data = defaults.data(forKey: "calculatorHistory"),
           let stored = try? JSONDecoder().decode([HistoryEntry].self, from: data) {
            history = stored
        } else {
            history = []
        }
    }

    var hasMemory: Bool { memory != 0 }

    /// Live result preview while typing (nil when the expression is
    /// incomplete, invalid, or just a bare number).
    var previewResult: String? {
        guard !justEvaluated, !expression.isEmpty else { return nil }
        guard let parsed = try? Parser.parse(expression) else { return nil }
        if case .number = parsed { return nil }
        guard let value = try? Evaluator.evaluate(parsed, context: context) else { return nil }
        return "= " + ResultFormatter.pretty(value, options: FormatterSettings.options)
    }

    private var context: EvaluationContext {
        EvaluationContext(angleMode: angleMode, variables: ["ans": lastValue ?? 0, "m": memory])
    }

    // MARK: - Key handling

    func insert(_ text: String) {
        errorText = nil
        if justEvaluated {
            let continuesResult = "+−×÷^%!°".contains(text.first ?? " ")
            if continuesResult, let value = lastValue {
                expression = ResultFormatter.plain(value, options: FormatterSettings.options) + text
            } else {
                expression = text
            }
            committedResult = nil
            justEvaluated = false
        } else {
            expression += text
        }
    }

    func equals() {
        guard !expression.isEmpty else { return }
        do {
            let value = try Evaluator.evaluate(expression, context: context)
            let options = FormatterSettings.options
            let pretty = ResultFormatter.pretty(value, options: options)
            committedResult = pretty
            lastValue = value
            errorText = nil
            justEvaluated = true
            history.insert(
                HistoryEntry(expression: expression,
                             resultPretty: pretty,
                             resultPlain: ResultFormatter.plain(value, options: options)),
                at: 0
            )
            if history.count > 50 { history.removeLast(history.count - 50) }
        } catch {
            errorText = (error as? MathError)?.errorDescription ?? "Error"
        }
    }

    func clear() {
        expression = ""
        committedResult = nil
        errorText = nil
        justEvaluated = false
    }

    var clearButtonShowsAC: Bool { expression.isEmpty && committedResult == nil }

    /// Multi-character sequences the keypad inserts, removed atomically on delete.
    private static let atomicTokens: [String] = {
        var tokens = Evaluator.functions.keys.map { $0 + "(" }
        tokens.append(contentsOf: ["rand()", "ans", "10^(", "2^(", "e^(", "^2", "^3", "^(", "√(", "∛(", "root("])
        return tokens.sorted { $0.count > $1.count }
    }()

    func backspace() {
        errorText = nil
        if justEvaluated {
            committedResult = nil
            justEvaluated = false
        }
        guard !expression.isEmpty else { return }
        if let token = Self.atomicTokens.first(where: { expression.hasSuffix($0) }) {
            expression.removeLast(token.count)
        } else {
            expression.removeLast()
        }
    }

    func toggleSign() {
        errorText = nil
        if justEvaluated, let value = lastValue {
            lastValue = -value
            let options = FormatterSettings.options
            committedResult = ResultFormatter.pretty(-value, options: options)
            expression = ResultFormatter.plain(-value, options: options)
            return
        }
        // Unwrap a trailing "(-n)".
        if let match = expression.firstMatch(of: /\(-([0-9.]+(?:E-?[0-9]+)?)\)$/) {
            expression.replaceSubrange(match.range, with: match.1)
            return
        }
        // Toggle the trailing number.
        if let match = expression.firstMatch(of: /([0-9.]+(?:E-?[0-9]+)?)$/) {
            let prefix = expression[..<match.range.lowerBound]
            if prefix.isEmpty {
                expression = "-" + expression
            } else if prefix.hasSuffix("-"), prefix.count == 1 {
                expression.removeFirst()
            } else {
                expression.replaceSubrange(match.range, with: "(-\(match.1))")
            }
            return
        }
        guard !expression.isEmpty else { return }
        expression = "-(" + expression + ")"
    }

    // MARK: - Memory

    private var currentValue: Double? {
        if justEvaluated { return lastValue }
        return try? Evaluator.evaluate(expression, context: context)
    }

    func memoryClear() { memory = 0 }
    func memoryAdd() { memory += currentValue ?? 0 }
    func memorySubtract() { memory -= currentValue ?? 0 }
    func memoryRecall() { insert(ResultFormatter.plain(memory, options: FormatterSettings.options)) }

    // MARK: - History

    func recall(_ entry: HistoryEntry) {
        expression = entry.resultPlain
        committedResult = nil
        justEvaluated = false
        errorText = nil
    }

    func clearHistory() { history = [] }

    private func persistHistory() {
        if let data = try? JSONEncoder().encode(history) {
            UserDefaults.standard.set(data, forKey: "calculatorHistory")
        }
    }

    /// Plain-text result for the Copy command.
    var copyableResult: String? {
        if justEvaluated, let value = lastValue {
            return ResultFormatter.plain(value, options: FormatterSettings.options)
        }
        if let value = try? Evaluator.evaluate(expression, context: context), value.isFinite {
            return ResultFormatter.plain(value, options: FormatterSettings.options)
        }
        return nil
    }

    func paste(_ text: String) {
        let sanitized = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: "")
        guard !sanitized.isEmpty, (try? Lexer.tokenize(sanitized)) != nil else { return }
        insert(sanitized)
    }
}
