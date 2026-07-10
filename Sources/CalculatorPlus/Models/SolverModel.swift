import SwiftUI
import Observation

// MARK: - Wolfram|Alpha Full Results API client

struct WolframPod: Decodable, Identifiable, Equatable {
    struct Subpod: Decodable, Equatable {
        struct Image: Decodable, Equatable {
            let src: String
            let width: Int
            let height: Int
        }
        let plaintext: String?
        let img: Image?
    }

    let title: String
    let id: String
    let subpods: [Subpod]

    private enum CodingKeys: String, CodingKey {
        case title, id, subpods
    }
}

struct WolframQueryResult: Decodable {
    let success: Bool
    let pods: [WolframPod]?
    let errorMessage: String?

    private enum CodingKeys: String, CodingKey {
        case success, pods, error
    }

    private struct APIError: Decodable {
        let msg: String
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        success = try container.decodeIfPresent(Bool.self, forKey: .success) ?? false
        pods = try container.decodeIfPresent([WolframPod].self, forKey: .pods)
        // "error" is either the boolean false or an {code, msg} object.
        if let apiError = try? container.decode(APIError.self, forKey: .error) {
            errorMessage = apiError.msg
        } else {
            errorMessage = nil
        }
    }
}

private struct WolframResponse: Decodable {
    let queryresult: WolframQueryResult
}

enum WolframError: Error, LocalizedError {
    case missingAppID
    case network(String)
    case api(String)
    case notUnderstood

    var errorDescription: String? {
        switch self {
        case .missingAppID:
            return "No Wolfram|Alpha App ID configured. Add one in Settings → Solver."
        case .network(let detail):
            return "Network error: \(detail)"
        case .api(let message):
            return "Wolfram|Alpha: \(message)"
        case .notUnderstood:
            return "Wolfram|Alpha couldn't interpret this input. Try rephrasing it."
        }
    }
}

enum WolframClient {
    /// Card background the pod images are rendered against (hex, no #).
    static let podBackgroundHex = "1C1C22"

    static func query(_ input: String, appID: String) async throws -> [WolframPod] {
        var components = URLComponents(string: "https://api.wolframalpha.com/v2/query")!
        components.queryItems = [
            URLQueryItem(name: "appid", value: appID),
            URLQueryItem(name: "input", value: input),
            URLQueryItem(name: "output", value: "json"),
            URLQueryItem(name: "format", value: "image,plaintext"),
            // Typeset images on our card color so results read like math,
            // not plaintext soup.
            URLQueryItem(name: "background", value: podBackgroundHex),
            URLQueryItem(name: "foreground", value: "white"),
            URLQueryItem(name: "fontsize", value: "16"),
            URLQueryItem(name: "width", value: "620"),
        ]
        let data: Data
        do {
            let (body, response) = try await URLSession.shared.data(from: components.url!)
            if let http = response as? HTTPURLResponse, http.statusCode != 200 {
                throw WolframError.api("HTTP \(http.statusCode)")
            }
            data = body
        } catch let error as WolframError {
            throw error
        } catch {
            throw WolframError.network(error.localizedDescription)
        }

        let result: WolframQueryResult
        do {
            result = try JSONDecoder().decode(WolframResponse.self, from: data).queryresult
        } catch {
            // Non-JSON body usually means a bad App ID ("Error 1: Invalid appid").
            if let text = String(data: data, encoding: .utf8), text.lowercased().contains("appid") {
                throw WolframError.api("Invalid App ID. Check Settings → Solver.")
            }
            throw WolframError.api("Unexpected response")
        }

        if let message = result.errorMessage {
            throw WolframError.api(message)
        }
        guard result.success, let pods = result.pods, !pods.isEmpty else {
            throw WolframError.notUnderstood
        }
        return pods
    }
}

// MARK: - Visual equation model

/// Structured math blocks the visual builder can insert.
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

    /// Wolfram-language rendering of a filled block.
    func wolframText(slots: [String]) -> String {
        func slot(_ index: Int) -> String {
            let value = slots.indices.contains(index) ? slots[index] : ""
            return value.trimmingCharacters(in: .whitespaces)
        }
        switch self {
        case .fraction: return "(\(slot(0)))/(\(slot(1)))"
        case .sqrt: return "sqrt(\(slot(0)))"
        case .nthRoot: return "(\(slot(1)))^(1/(\(slot(0))))"
        case .power: return "^(\(slot(0)))"
        case .subscriptScript: return "_\(slot(0))"
        case .integral: return "integral_(\(slot(0)))^(\(slot(1))) (\(slot(2))) d\(slot(3))"
        case .sum: return "sum_(\(slot(0))=\(slot(1)))^(\(slot(2))) (\(slot(3)))"
        case .product: return "product_(\(slot(0))=\(slot(1)))^(\(slot(2))) (\(slot(3)))"
        case .derivative: return "d/d\(slot(0)) (\(slot(1)))"
        case .limit: return "limit of (\(slot(2))) as \(slot(0)) -> \(slot(1))"
        case .matrix2x2: return "{{\(slot(0)), \(slot(1))}, {\(slot(2)), \(slot(3))}}"
        }
    }
}

/// One element of the visual equation: free text or a structured block.
struct MathSegment: Identifiable, Codable, Equatable {
    enum Kind: Codable, Equatable {
        case text(String)
        case block(MathBlockKind, slots: [String])
    }

    var id = UUID()
    var kind: Kind

    static func text(_ value: String) -> MathSegment { MathSegment(kind: .text(value)) }
    static func block(_ kind: MathBlockKind) -> MathSegment {
        MathSegment(kind: .block(kind, slots: Array(repeating: "", count: kind.slotHints.count)))
    }

    var textValue: String {
        get { if case .text(let value) = kind { return value }; return "" }
        set { if case .text = kind { kind = .text(newValue) } }
    }

    var blockKind: MathBlockKind? {
        if case .block(let kind, _) = kind { return kind }
        return nil
    }

    subscript(slot index: Int) -> String {
        get {
            if case .block(_, let slots) = kind, slots.indices.contains(index) { return slots[index] }
            return ""
        }
        set {
            if case .block(let blockKind, var slots) = kind, slots.indices.contains(index) {
                slots[index] = newValue
                kind = .block(blockKind, slots: slots)
            }
        }
    }

    var wolframText: String {
        switch kind {
        case .text(let value): return value
        case .block(let kind, let slots): return kind.wolframText(slots: slots)
        }
    }

    var hasEmptySlots: Bool {
        if case .block(_, let slots) = kind {
            return slots.contains { $0.trimmingCharacters(in: .whitespaces).isEmpty }
        }
        return false
    }
}

// MARK: - Solver model

@MainActor @Observable
final class SolverModel {
    enum EditorMode: String, CaseIterable {
        case visual = "Builder"
        case text = "Text"
    }

    var editorMode: EditorMode {
        didSet { UserDefaults.standard.set(editorMode.rawValue, forKey: "solverEditorMode") }
    }

    /// Visual builder content.
    var segments: [MathSegment] {
        didSet { persistSegments() }
    }

    /// Raw text/LaTeX content (Text mode).
    var input: String {
        didSet { UserDefaults.standard.set(input, forKey: "solverInput") }
    }

    var pods: [WolframPod] = []
    var isLoading = false
    var errorMessage: String?
    /// The query the current `pods` answer, shown above results.
    var solvedQuery: String?
    private var activeTask: Task<Void, Never>?

    /// Plain symbol inserts (not structured blocks).
    static let symbols: [(symbol: String, insert: String)] = [
        ("π", "π"), ("θ", "θ"), ("∞", "∞"), ("±", "±"),
        ("≤", "≤"), ("≥", "≥"), ("≠", "≠"), ("→", "->"),
    ]

    init() {
        input = UserDefaults.standard.string(forKey: "solverInput") ?? "solve x^2 - 5x + 6 = 0"
        editorMode = EditorMode(rawValue: UserDefaults.standard.string(forKey: "solverEditorMode") ?? "") ?? .visual
        if let data = UserDefaults.standard.data(forKey: "solverSegments"),
           let stored = try? JSONDecoder().decode([MathSegment].self, from: data), !stored.isEmpty {
            segments = stored
        } else {
            segments = [.text("solve x^2 - 5x + 6 = 0")]
        }
    }

    var appID: String {
        UserDefaults.standard.string(forKey: "wolframAppID")?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    // MARK: Visual editing

    func addBlock(_ kind: MathBlockKind) {
        // Drop a trailing empty text segment so blocks sit next to the text.
        if let last = segments.last, last.blockKind == nil,
           last.textValue.isEmpty, segments.count > 1 {
            segments.removeLast()
        }
        segments.append(.block(kind))
        segments.append(.text(""))
    }

    func insertSymbol(_ text: String) {
        if editorMode == .text {
            input += text
            return
        }
        if let index = segments.lastIndex(where: { $0.blockKind == nil }) {
            segments[index].textValue += text
        } else {
            segments.append(.text(text))
        }
    }

    func removeSegment(_ id: MathSegment.ID) {
        segments.removeAll { $0.id == id }
        if segments.isEmpty { segments = [.text("")] }
    }

    func clearEquation() {
        if editorMode == .visual {
            segments = [.text("")]
        } else {
            input = ""
        }
    }

    /// The query string sent to Wolfram|Alpha for the active editor mode.
    var queryText: String {
        switch editorMode {
        case .visual:
            return segments.map(\.wolframText)
                .filter { !$0.isEmpty }
                .joined(separator: " ")
                .trimmingCharacters(in: .whitespaces)
        case .text:
            return input.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    // MARK: Solving

    func solve() {
        let query = queryText
        guard !query.isEmpty else { return }
        if editorMode == .visual, segments.contains(where: \.hasEmptySlots) {
            errorMessage = "Fill in every field of the building blocks before solving."
            return
        }
        if editorMode == .text, query.contains("☐") {
            errorMessage = "Fill in the placeholders (☐) before solving."
            return
        }
        guard !appID.isEmpty else {
            errorMessage = WolframError.missingAppID.errorDescription
            return
        }

        activeTask?.cancel()
        isLoading = true
        errorMessage = nil
        let appID = self.appID
        activeTask = Task {
            do {
                let pods = try await WolframClient.query(query, appID: appID)
                guard !Task.isCancelled else { return }
                self.pods = pods
                self.solvedQuery = query
            } catch {
                guard !Task.isCancelled else { return }
                self.pods = []
                self.solvedQuery = nil
                self.errorMessage = (error as? WolframError)?.errorDescription ?? error.localizedDescription
            }
            self.isLoading = false
        }
    }

    /// Fallback: open the query on wolframalpha.com.
    var websiteURL: URL? {
        var components = URLComponents(string: "https://www.wolframalpha.com/input")
        components?.queryItems = [URLQueryItem(name: "i", value: queryText)]
        return components?.url
    }

    private func persistSegments() {
        if let data = try? JSONEncoder().encode(segments) {
            UserDefaults.standard.set(data, forKey: "solverSegments")
        }
    }
}
