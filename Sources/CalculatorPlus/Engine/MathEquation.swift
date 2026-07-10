import Foundation

// MARK: - Visual equation model

/// Structured math blocks the visual builder can insert. Block slots hold
/// full sub-equations, so blocks nest (a fraction inside an integral, …).
enum MathBlockKind: String, Codable, CaseIterable, Identifiable {
    case fraction, sqrt, nthRoot, power, subscriptScript
    case integral, sum, product, derivative, limit, matrix2x2

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .fraction: return "a⁄b"
        case .sqrt: return "√"
        case .nthRoot: return "ⁿ√"
        case .power: return "xⁿ"
        case .subscriptScript: return "xₙ"
        case .integral: return "∫"
        case .sum: return "∑"
        case .product: return "∏"
        case .derivative: return "d⁄dx"
        case .limit: return "lim"
        case .matrix2x2: return "(⠿)"
        }
    }

    var name: String {
        switch self {
        case .fraction: return "Fraction"
        case .sqrt: return "Square root"
        case .nthRoot: return "nth root"
        case .power: return "Power"
        case .subscriptScript: return "Subscript"
        case .integral: return "Definite integral"
        case .sum: return "Sum"
        case .product: return "Product"
        case .derivative: return "Derivative"
        case .limit: return "Limit"
        case .matrix2x2: return "Matrix 2×2"
        }
    }

    /// Placeholder hints, one per slot.
    var slotHints: [String] {
        switch self {
        case .fraction: return ["a", "b"]
        case .sqrt: return ["x"]
        case .nthRoot: return ["n", "x"]
        case .power: return ["n"]
        case .subscriptScript: return ["n"]
        case .integral: return ["a", "b", "f(x)", "x"]
        case .sum: return ["n", "1", "N", "aₙ"]
        case .product: return ["n", "1", "N", "aₙ"]
        case .derivative: return ["x", "f(x)"]
        case .limit: return ["x", "a", "f(x)"]
        case .matrix2x2: return ["a", "b", "c", "d"]
        }
    }

    /// LaTeX snippet used when the editor is in Text mode.
    var latexSnippet: String {
        switch self {
        case .fraction: return "\\frac{☐}{☐}"
        case .sqrt: return "\\sqrt{☐}"
        case .nthRoot: return "\\sqrt[☐]{☐}"
        case .power: return "^{☐}"
        case .subscriptScript: return "_{☐}"
        case .integral: return "\\int_{☐}^{☐} ☐ \\,dx"
        case .sum: return "\\sum_{n=1}^{☐} ☐"
        case .product: return "\\prod_{n=1}^{☐} ☐"
        case .derivative: return "\\frac{d}{dx} ☐"
        case .limit: return "\\lim_{x \\to ☐} ☐"
        case .matrix2x2: return "\\begin{pmatrix} ☐ & ☐ \\\\ ☐ & ☐ \\end{pmatrix}"
        }
    }

    /// Wolfram-language rendering of a filled block. Empty optional slots
    /// fall back sensibly: indefinite integrals, √ for an empty root degree,
    /// `x` for empty variables, ∞ for an empty sum/product upper bound.
    func wolframText(slots: [String]) -> String {
        func slot(_ index: Int) -> String {
            let value = slots.indices.contains(index) ? slots[index] : ""
            return value.trimmingCharacters(in: .whitespaces)
        }
        func filled(_ index: Int) -> Bool { !slot(index).isEmpty }

        switch self {
        case .fraction: return "(\(slot(0)))/(\(slot(1)))"
        case .sqrt: return "sqrt(\(slot(0)))"
        case .nthRoot:
            return filled(0) ? "(\(slot(1)))^(1/(\(slot(0))))" : "sqrt(\(slot(1)))"
        case .power: return "^(\(slot(0)))"
        case .subscriptScript: return "_\(slot(0))"
        case .integral:
            let variable = filled(3) ? slot(3) : "x"
            if filled(0) || filled(1) {
                return "integral_(\(slot(0)))^(\(slot(1))) (\(slot(2))) d\(variable)"
            }
            return "integrate (\(slot(2))) d\(variable)"
        case .sum, .product:
            let word = self == .sum ? "sum" : "product"
            if !filled(0), !filled(1), !filled(2) {
                return "\(word) (\(slot(3)))"
            }
            let variable = filled(0) ? slot(0) : "n"
            let upper = filled(2) ? slot(2) : "infinity"
            return "\(word)_(\(variable)=\(slot(1)))^(\(upper)) (\(slot(3)))"
        case .derivative:
            return "d/d\(filled(0) ? slot(0) : "x") (\(slot(1)))"
        case .limit:
            return "limit of (\(slot(2))) as \(filled(0) ? slot(0) : "x") -> \(slot(1))"
        case .matrix2x2:
            return "{{\(slot(0)), \(slot(1))}, {\(slot(2)), \(slot(3))}}"
        }
    }

    /// Validation with per-slot requirements (audited so that legitimate
    /// partial fills — indefinite integrals, unbounded sums, default
    /// variables — are allowed). Returns a user-facing error, or nil.
    func validationError(slotFilled: [Bool]) -> String? {
        func filled(_ index: Int) -> Bool { slotFilled.indices.contains(index) && slotFilled[index] }
        switch self {
        case .fraction:
            if !filled(0) || !filled(1) { return "Fraction needs both a numerator and a denominator." }
        case .sqrt:
            if !filled(0) { return "Square root needs an expression under the radical." }
        case .nthRoot:
            if !filled(1) { return "Root needs an expression under the radical (empty degree means √)." }
        case .power:
            if !filled(0) { return "Power needs an exponent." }
        case .subscriptScript:
            if !filled(0) { return "Subscript needs a value." }
        case .integral:
            if !filled(2) { return "Integral needs an integrand." }
            if filled(0) != filled(1) {
                return "Fill both integral bounds, or leave both empty for an indefinite integral."
            }
        case .sum, .product:
            let word = self == .sum ? "Sum" : "Product"
            if !filled(3) { return "\(word) needs a body expression." }
            // Allowed: no bounds at all, or a start value (variable defaults
            // to n, upper bound defaults to ∞).
            if !filled(1), filled(0) || filled(2) {
                return "\(word) bounds need at least a start value (e.g. n = 1), or leave all bounds empty."
            }
        case .derivative:
            if !filled(1) { return "Derivative needs an expression to differentiate." }
        case .limit:
            if !filled(2) { return "Limit needs a body expression." }
            if !filled(1) { return "Limit needs an approach value (the a in x → a)." }
        case .matrix2x2:
            if !slotFilled.allSatisfy({ $0 }) { return "Fill all four matrix entries." }
        }
        return nil
    }
}

/// One element of the visual equation: free text or a structured block
/// whose slots are themselves sub-equations (arrays of segments).
struct MathSegment: Identifiable, Codable, Equatable {
    enum Kind: Codable, Equatable {
        case text(String)
        case block(MathBlockKind, slots: [[MathSegment]])
    }

    var id = UUID()
    var kind: Kind

    static func text(_ value: String) -> MathSegment { MathSegment(kind: .text(value)) }
    static func block(_ kind: MathBlockKind) -> MathSegment {
        MathSegment(kind: .block(kind, slots: kind.slotHints.map { _ in [.text("")] }))
    }

    var textValue: String {
        get { if case .text(let value) = kind { return value }; return "" }
        set { if case .text = kind { kind = .text(newValue) } }
    }

    var blockKind: MathBlockKind? {
        if case .block(let kind, _) = kind { return kind }
        return nil
    }

    var slots: [[MathSegment]] {
        get { if case .block(_, let slots) = kind { return slots }; return [] }
        set { if case .block(let blockKind, _) = kind { kind = .block(blockKind, slots: newValue) } }
    }
}

/// Tree operations for the recursive segment model.
enum MathEquation {
    static func wolframText(of line: [MathSegment]) -> String {
        line.map { segment -> String in
            switch segment.kind {
            case .text(let value):
                return value.trimmingCharacters(in: .whitespaces)
            case .block(let kind, let slots):
                return kind.wolframText(slots: slots.map(wolframText(of:)))
            }
        }
        .filter { !$0.isEmpty }
        .joined(separator: " ")
    }

    /// First validation error anywhere in the tree (deepest blocks first,
    /// so "fraction inside integral" errors point at the fraction).
    static func validationError(in line: [MathSegment]) -> String? {
        for segment in line {
            guard case .block(let kind, let slots) = segment.kind else { continue }
            for slot in slots {
                if let nested = validationError(in: slot) { return nested }
            }
            let slotFilled = slots.map { !wolframText(of: $0).isEmpty }
            if let error = kind.validationError(slotFilled: slotFilled) { return error }
        }
        return nil
    }

    // MARK: Tree editing (all keyed by text-segment id)

    static func textValue(id: UUID, in line: [MathSegment]) -> String? {
        for segment in line {
            switch segment.kind {
            case .text(let value):
                if segment.id == id { return value }
            case .block(_, let slots):
                for slot in slots {
                    if let found = textValue(id: id, in: slot) { return found }
                }
            }
        }
        return nil
    }

    @discardableResult
    static func setText(_ value: String, id: UUID, in line: inout [MathSegment]) -> Bool {
        for index in line.indices {
            switch line[index].kind {
            case .text:
                if line[index].id == id {
                    line[index].kind = .text(value)
                    return true
                }
            case .block:
                var slots = line[index].slots
                for slotIndex in slots.indices {
                    if setText(value, id: id, in: &slots[slotIndex]) {
                        line[index].slots = slots
                        return true
                    }
                }
            }
        }
        return false
    }

    /// Inserts a new block right after the text segment `id`, wherever it
    /// lives in the tree (this is what makes nesting work: focus a slot,
    /// press a palette button). Returns the id of the block's first slot
    /// text field so focus can move into it.
    @discardableResult
    static func insertBlock(_ kind: MathBlockKind, afterText id: UUID,
                            in line: inout [MathSegment]) -> UUID? {
        for index in line.indices {
            switch line[index].kind {
            case .text:
                if line[index].id == id {
                    let block = MathSegment.block(kind)
                    let firstSlotText = block.slots.first?.first?.id
                    line.insert(contentsOf: [block, .text("")], at: index + 1)
                    return firstSlotText
                }
            case .block:
                var slots = line[index].slots
                for slotIndex in slots.indices {
                    if let focus = insertBlock(kind, afterText: id, in: &slots[slotIndex]) {
                        line[index].slots = slots
                        return focus
                    }
                }
            }
        }
        return nil
    }

    @discardableResult
    static func appendText(_ text: String, toTextSegment id: UUID, in line: inout [MathSegment]) -> Bool {
        guard let current = textValue(id: id, in: line) else { return false }
        return setText(current + text, id: id, in: &line)
    }

    /// Backspace-style deletion: removes the block segment immediately
    /// before the text segment `id` (wherever it lives in the tree), then
    /// merges the text run with a preceding text run if one is exposed.
    /// Returns the id of the text segment that should hold focus, or nil
    /// when there is no block to delete there.
    static func deleteBlockBefore(textID: UUID, in line: inout [MathSegment]) -> UUID? {
        if let index = line.firstIndex(where: { $0.id == textID }) {
            guard case .text(let currentText) = line[index].kind,
                  index > 0, line[index - 1].blockKind != nil else { return nil }
            line.remove(at: index - 1)
            let newIndex = index - 1
            if newIndex > 0, case .text(let previousText) = line[newIndex - 1].kind {
                let mergedID = line[newIndex - 1].id
                line[newIndex - 1].kind = .text(previousText + currentText)
                line.remove(at: newIndex)
                return mergedID
            }
            return line[newIndex].id
        }
        for index in line.indices {
            guard case .block = line[index].kind else { continue }
            var slots = line[index].slots
            for slotIndex in slots.indices {
                if let focus = deleteBlockBefore(textID: textID, in: &slots[slotIndex]) {
                    line[index].slots = slots
                    return focus
                }
            }
        }
        return nil
    }

    @discardableResult
    static func removeSegment(id: UUID, in line: inout [MathSegment]) -> Bool {
        if let index = line.firstIndex(where: { $0.id == id }) {
            line.remove(at: index)
            if line.isEmpty { line = [.text("")] }
            return true
        }
        for index in line.indices {
            guard case .block = line[index].kind else { continue }
            var slots = line[index].slots
            for slotIndex in slots.indices {
                if removeSegment(id: id, in: &slots[slotIndex]) {
                    line[index].slots = slots
                    return true
                }
            }
        }
        return false
    }
}
