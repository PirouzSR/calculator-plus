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
    static func query(_ input: String, appID: String) async throws -> [WolframPod] {
        var components = URLComponents(string: "https://api.wolframalpha.com/v2/query")!
        components.queryItems = [
            URLQueryItem(name: "appid", value: appID),
            URLQueryItem(name: "input", value: input),
            URLQueryItem(name: "output", value: "json"),
            URLQueryItem(name: "format", value: "plaintext,image"),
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

/// A LaTeX building block the palette can insert. `☐` marks placeholders.
struct LatexBlock: Identifiable {
    let symbol: String
    let name: String
    let snippet: String
    var id: String { name }
}

@MainActor @Observable
final class SolverModel {
    var input: String {
        didSet { UserDefaults.standard.set(input, forKey: "solverInput") }
    }
    var pods: [WolframPod] = []
    var isLoading = false
    var errorMessage: String?
    private var activeTask: Task<Void, Never>?

    init() {
        input = UserDefaults.standard.string(forKey: "solverInput") ?? "solve x^2 - 5x + 6 = 0"
    }

    var appID: String {
        UserDefaults.standard.string(forKey: "wolframAppID")?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    static let blocks: [LatexBlock] = [
        LatexBlock(symbol: "a⁄b", name: "Fraction", snippet: "\\frac{☐}{☐}"),
        LatexBlock(symbol: "√", name: "Square root", snippet: "\\sqrt{☐}"),
        LatexBlock(symbol: "ⁿ√", name: "nth root", snippet: "\\sqrt[☐]{☐}"),
        LatexBlock(symbol: "xⁿ", name: "Power", snippet: "^{☐}"),
        LatexBlock(symbol: "xₙ", name: "Subscript", snippet: "_{☐}"),
        LatexBlock(symbol: "∫", name: "Integral", snippet: "\\int_{☐}^{☐} ☐ \\,dx"),
        LatexBlock(symbol: "∑", name: "Sum", snippet: "\\sum_{n=1}^{☐} ☐"),
        LatexBlock(symbol: "∏", name: "Product", snippet: "\\prod_{n=1}^{☐} ☐"),
        LatexBlock(symbol: "d⁄dx", name: "Derivative", snippet: "\\frac{d}{dx} ☐"),
        LatexBlock(symbol: "lim", name: "Limit", snippet: "\\lim_{x \\to ☐} ☐"),
        LatexBlock(symbol: "(⠿)", name: "Matrix 2×2", snippet: "\\begin{pmatrix} ☐ & ☐ \\\\ ☐ & ☐ \\end{pmatrix}"),
        LatexBlock(symbol: "π", name: "Pi", snippet: "\\pi"),
        LatexBlock(symbol: "θ", name: "Theta", snippet: "\\theta"),
        LatexBlock(symbol: "∞", name: "Infinity", snippet: "\\infty"),
        LatexBlock(symbol: "±", name: "Plus-minus", snippet: "\\pm"),
        LatexBlock(symbol: "≤", name: "Less or equal", snippet: "\\le"),
        LatexBlock(symbol: "≥", name: "Greater or equal", snippet: "\\ge"),
        LatexBlock(symbol: "≠", name: "Not equal", snippet: "\\ne"),
    ]

    /// Insert a building block at the caret (or append when no selection).
    func insert(_ block: LatexBlock, selection: inout TextSelection?) {
        let snippet = block.snippet
        if let sel = selection, case .selection(let range) = sel.indices {
            input.replaceSubrange(range, with: snippet)
            // Place the caret at the first placeholder so typing fills it.
            if let placeholder = input.range(of: "☐", range: range.lowerBound..<input.endIndex) {
                selection = TextSelection(range: placeholder)
            }
        } else {
            if !input.isEmpty, !input.hasSuffix(" ") { input += " " }
            input += snippet
        }
    }

    func solve() {
        let query = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        guard !query.contains("☐") else {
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
            } catch {
                guard !Task.isCancelled else { return }
                self.pods = []
                self.errorMessage = (error as? WolframError)?.errorDescription ?? error.localizedDescription
            }
            self.isLoading = false
        }
    }

    /// Fallback: open the query on wolframalpha.com.
    var websiteURL: URL? {
        var components = URLComponents(string: "https://www.wolframalpha.com/input")
        components?.queryItems = [URLQueryItem(name: "i", value: input)]
        return components?.url
    }
}
