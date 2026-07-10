import SwiftUI
import Observation

/// The visible region of the 2D graph. Square units: one scale factor
/// serves both axes (Desmos-style default).
struct Viewport: Codable, Equatable {
    var centerX: Double = 0
    var centerY: Double = 0
    var pointsPerUnit: Double = 60

    func xRange(width: Double) -> ClosedRange<Double> {
        let half = width / (2 * pointsPerUnit)
        return (centerX - half)...(centerX + half)
    }

    func yRange(height: Double) -> ClosedRange<Double> {
        let half = height / (2 * pointsPerUnit)
        return (centerY - half)...(centerY + half)
    }

    func toScreen(_ point: (x: Double, y: Double), in size: CGSize) -> CGPoint {
        CGPoint(x: size.width / 2 + (point.x - centerX) * pointsPerUnit,
                y: size.height / 2 - (point.y - centerY) * pointsPerUnit)
    }

    func fromScreen(_ point: CGPoint, in size: CGSize) -> (x: Double, y: Double) {
        (x: centerX + (point.x - size.width / 2) / pointsPerUnit,
         y: centerY - (point.y - size.height / 2) / pointsPerUnit)
    }

    mutating func pan(byScreenDelta delta: CGSize) {
        centerX -= delta.width / pointsPerUnit
        centerY += delta.height / pointsPerUnit
    }

    /// Zoom keeping the math point under `anchor` (view coordinates) fixed.
    mutating func zoom(by factor: Double, anchor: CGPoint, in size: CGSize) {
        let before = fromScreen(anchor, in: size)
        pointsPerUnit = min(max(pointsPerUnit * factor, 1e-6), 1e9)
        let after = fromScreen(anchor, in: size)
        centerX += before.x - after.x
        centerY += before.y - after.y
    }
}

/// Desmos-inspired curve palette.
enum GraphPalette {
    static let colors: [Color] = [
        Color(red: 0.28, green: 0.56, blue: 0.85),  // blue
        Color(red: 0.86, green: 0.35, blue: 0.33),  // red
        Color(red: 0.30, green: 0.66, blue: 0.39),  // green
        Color(red: 0.60, green: 0.42, blue: 0.83),  // purple
        Color(red: 0.98, green: 0.58, blue: 0.22),  // orange
        Color(red: 0.35, green: 0.75, blue: 0.78),  // teal
    ]

    static func color(_ index: Int) -> Color {
        colors[((index % colors.count) + colors.count) % colors.count]
    }

    /// The same palette as raw RGB, for vertex-color meshes.
    static let rgbValues: [SIMD3<Float>] = [
        SIMD3(0.28, 0.56, 0.85),
        SIMD3(0.86, 0.35, 0.33),
        SIMD3(0.30, 0.66, 0.39),
        SIMD3(0.60, 0.42, 0.83),
        SIMD3(0.98, 0.58, 0.22),
        SIMD3(0.35, 0.75, 0.78),
    ]

    static func rgb(_ index: Int) -> SIMD3<Float> {
        rgbValues[((index % rgbValues.count) + rgbValues.count) % rgbValues.count]
    }
}

/// Drives the 2D graphing mode: expression list, parameter sliders, viewport.
@MainActor @Observable
final class GraphModel {
    struct Item: Identifiable, Codable, Equatable {
        var id = UUID()
        var text: String = ""
        var colorIndex: Int = 0
        var isVisible: Bool = true
    }

    var items: [Item] {
        didSet { persist() }
    }
    var sliderValues: [String: Double] {
        didSet { persist() }
    }
    var viewport: Viewport {
        didSet { persist() }
    }
    var showsIntersections: Bool {
        didSet { UserDefaults.standard.set(showsIntersections, forKey: "graphShowsIntersections") }
    }

    private var parseCache: [String: Result<Expr, MathError>] = [:]

    init() {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: "graphItems"),
           let stored = try? JSONDecoder().decode([Item].self, from: data), !stored.isEmpty {
            items = stored
        } else {
            items = [Item(text: "sin(x)", colorIndex: 0),
                     Item(text: "a x^2 - 2", colorIndex: 1)]
        }
        if let data = defaults.data(forKey: "graphSliders"),
           let stored = try? JSONDecoder().decode([String: Double].self, from: data) {
            sliderValues = stored
        } else {
            sliderValues = ["a": 0.25]
        }
        if let data = defaults.data(forKey: "graphViewport"),
           let stored = try? JSONDecoder().decode(Viewport.self, from: data) {
            viewport = stored
        } else {
            viewport = Viewport()
        }
        showsIntersections = defaults.bool(forKey: "graphShowsIntersections")
    }

    // MARK: - Expressions

    func addItem() {
        let usedColors = Set(items.map(\.colorIndex))
        let nextColor = (0..<GraphPalette.colors.count).first { !usedColors.contains($0) }
            ?? items.count % GraphPalette.colors.count
        items.append(Item(text: "", colorIndex: nextColor))
    }

    func removeItem(_ item: Item) {
        items.removeAll { $0.id == item.id }
        if items.isEmpty { addItem() }
    }

    /// Parsed AST for an item, cached by source text.
    /// Tolerates a leading "y =" or "f(x) =" if the user types one.
    func compiled(_ text: String) -> Result<Expr, MathError>? {
        var trimmed = text.trimmingCharacters(in: .whitespaces)
        if let match = trimmed.firstMatch(of: /^([a-zA-Z]\w*\s*\(\s*x\s*\)|y)\s*=\s*/) {
            trimmed = String(trimmed[match.range.upperBound...])
        }
        guard !trimmed.isEmpty else { return nil }
        if let cached = parseCache[trimmed] { return cached }
        let result: Result<Expr, MathError>
        do {
            result = .success(try Parser.parse(trimmed))
        } catch let error as MathError {
            result = .failure(error)
        } catch {
            result = .failure(.unexpectedToken)
        }
        if parseCache.count > 200 { parseCache.removeAll() }
        parseCache[trimmed] = result
        return result
    }

    // MARK: - Parameter sliders

    /// Free variables across all expressions (everything but x and known constants),
    /// each of which gets a parameter slider.
    var freeVariables: [String] {
        var names: Set<String> = []
        for item in items {
            if case .success(let expr)? = compiled(item.text) {
                names.formUnion(expr.variables)
            }
        }
        names.remove("x")
        for constant in Evaluator.constants.keys { names.remove(constant) }
        return names.sorted()
    }

    func sliderBinding(for name: String) -> Binding<Double> {
        Binding(
            get: { [weak self] in self?.sliderValues[name] ?? 1 },
            set: { [weak self] in self?.sliderValues[name] = $0 }
        )
    }

    var evaluationVariables: [String: Double] {
        var variables = sliderValues
        for name in freeVariables where variables[name] == nil {
            variables[name] = 1
        }
        return variables
    }

    func resetViewport() {
        viewport = Viewport()
    }

    // MARK: - Persistence

    private func persist() {
        let defaults = UserDefaults.standard
        if let data = try? JSONEncoder().encode(items) { defaults.set(data, forKey: "graphItems") }
        if let data = try? JSONEncoder().encode(sliderValues) { defaults.set(data, forKey: "graphSliders") }
        if let data = try? JSONEncoder().encode(viewport) { defaults.set(data, forKey: "graphViewport") }
    }
}
