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
    /// The focused text field in the visual builder (set by the view);
    /// palette inserts land here, which is how blocks nest inside slots.
    var focusedTextID: UUID?
    /// Set by insertions so the view can move focus into a new block's
    /// first slot.
    var pendingFocusID: UUID?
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

    /// Insert a block at the focused text field (nesting into block slots),
    /// or append at the top level when nothing is focused.
    func addBlock(_ kind: MathBlockKind) {
        var line = segments
        if let focused = focusedTextID,
           let focusTarget = MathEquation.insertBlock(kind, afterText: focused, in: &line) {
            segments = line
            pendingFocusID = focusTarget
            return
        }
        // Drop a trailing empty top-level text segment so blocks sit snug.
        if let last = line.last, last.blockKind == nil,
           last.textValue.isEmpty, line.count > 1 {
            line.removeLast()
        }
        let block = MathSegment.block(kind)
        pendingFocusID = block.slots.first?.first?.id
        line.append(contentsOf: [block, .text("")])
        segments = line
    }

    func insertSymbol(_ text: String) {
        if editorMode == .text {
            input += text
            return
        }
        var line = segments
        if let focused = focusedTextID,
           MathEquation.appendText(text, toTextSegment: focused, in: &line) {
            segments = line
            return
        }
        if let index = segments.lastIndex(where: { $0.blockKind == nil }) {
            segments[index].textValue += text
        } else {
            segments.append(.text(text))
        }
    }

    func textBinding(for id: UUID) -> Binding<String> {
        Binding(
            get: { [weak self] in
                guard let self else { return "" }
                return MathEquation.textValue(id: id, in: self.segments) ?? ""
            },
            set: { [weak self] newValue in
                guard let self else { return }
                var line = self.segments
                if MathEquation.setText(newValue, id: id, in: &line) {
                    self.segments = line
                }
            }
        )
    }

    func removeSegment(_ id: MathSegment.ID) {
        var line = segments
        MathEquation.removeSegment(id: id, in: &line)
        segments = line
    }

    /// Backspace in an empty text field deletes the block right before it,
    /// like deleting any other character. Returns false when there is no
    /// block there (so the key event falls through to normal handling).
    func deleteBlock(beforeText id: UUID) -> Bool {
        var line = segments
        guard let focusTarget = MathEquation.deleteBlockBefore(textID: id, in: &line) else {
            return false
        }
        segments = line
        pendingFocusID = focusTarget
        return true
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
            return MathEquation.wolframText(of: segments)
        case .text:
            return input.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    // MARK: Solving

    func solve() {
        let query = queryText
        guard !query.isEmpty else { return }
        if editorMode == .visual, let validation = MathEquation.validationError(in: segments) {
            errorMessage = validation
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
