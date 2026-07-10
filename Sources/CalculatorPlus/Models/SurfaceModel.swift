import Foundation
import Observation
import simd

/// Pure mesh data for a surface z = f(x, y), ready for SceneKit assembly.
/// Math z maps to scene Y (SceneKit is y-up).
struct SurfaceMesh {
    var positions: [SIMD3<Float>]
    var normals: [SIMD3<Float>]
    var colors: [SIMD4<Float>]
    var indices: [UInt32]
    var zMin: Double
    var zMax: Double
    // Raw sample grid, kept for intersection-line extraction.
    var gridSize: Int
    var domain: Double
    var zValues: [Double]
    var valid: [Bool]
}

/// Highlight polylines: coordinate-plane cross-sections (x = 0, y = 0),
/// z = 0 level-set contours, and surface–surface intersection curves.
/// Line-list layout (every index pair is one segment).
struct SurfaceLines {
    var crossSectionPoints: [SIMD3<Float>] = []
    var crossSectionIndices: [UInt32] = []
    var contourPoints: [SIMD3<Float>] = []
    var contourIndices: [UInt32] = []
    var surfacePoints: [SIMD3<Float>] = []
    var surfaceIndices: [UInt32] = []

    var isEmpty: Bool {
        crossSectionIndices.isEmpty && contourIndices.isEmpty && surfaceIndices.isEmpty
    }
}

/// Drives the 3D surface mode: expression list + sampling/mesh math.
@MainActor @Observable
final class SurfaceModel {
    struct Item: Identifiable, Codable, Equatable {
        var id = UUID()
        var text: String = ""
        var colorIndex: Int = 0
        var isVisible: Bool = true
    }

    var items: [Item] {
        didSet { persist() }
    }
    var domain: Double {
        didSet { UserDefaults.standard.set(domain, forKey: "surfaceDomain") }
    }
    var resolution: Double = 130
    var wireframe = false
    var showsIntersections: Bool {
        didSet { UserDefaults.standard.set(showsIntersections, forKey: "surfaceShowsIntersections") }
    }

    init() {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: "surfaceItems"),
           let stored = try? JSONDecoder().decode([Item].self, from: data), !stored.isEmpty {
            items = stored
        } else {
            // Migrate the pre-multi-surface single expression if present.
            let legacy = defaults.string(forKey: "surfaceExpression") ?? "sin(x) cos(y)"
            items = [Item(text: legacy, colorIndex: 0)]
        }
        let storedDomain = defaults.double(forKey: "surfaceDomain")
        domain = storedDomain > 0 ? storedDomain : 6
        showsIntersections = defaults.bool(forKey: "surfaceShowsIntersections")
    }

    // MARK: - Expression list

    func addItem(text: String = "") {
        let usedColors = Set(items.map(\.colorIndex))
        let nextColor = (0..<GraphPalette.colors.count).first { !usedColors.contains($0) }
            ?? items.count % GraphPalette.colors.count
        items.append(Item(text: text, colorIndex: nextColor))
    }

    func removeItem(_ item: Item) {
        items.removeAll { $0.id == item.id }
        if items.isEmpty { items = [Item()] }
    }

    /// Parse/validation error for one row (nil when OK or empty).
    func parseError(for item: Item) -> String? {
        let trimmed = normalized(item.text)
        guard !trimmed.isEmpty else { return nil }
        do {
            let expr = try Parser.parse(trimmed)
            let unknown = expr.variables.subtracting(["x", "y"]).subtracting(Evaluator.constants.keys)
            guard unknown.isEmpty else {
                return "Unknown variable: \(unknown.sorted().joined(separator: ", "))"
            }
            return nil
        } catch {
            return (error as? MathError)?.errorDescription ?? "Invalid expression"
        }
    }

    /// Tolerates a leading "z =" or "f(x, y) =".
    private func normalized(_ text: String) -> String {
        var trimmed = text.trimmingCharacters(in: .whitespaces)
        if let match = trimmed.firstMatch(of: /^([a-zA-Z]\w*\s*\([^)]*\)|z)\s*=\s*/) {
            trimmed = String(trimmed[match.range.upperBound...])
        }
        return trimmed
    }

    // MARK: - Mesh building

    /// Samples every visible, parseable surface over [-domain, domain]² on a
    /// shared grid (which makes surface–surface intersections cheap).
    func buildMeshes() -> [(item: Item, mesh: SurfaceMesh)] {
        let visible = items.filter { item in
            item.isVisible && parseError(for: item) == nil
                && !normalized(item.text).isEmpty
        }
        let useHeightGradient = visible.count == 1
        return visible.compactMap { item in
            guard let expr = try? Parser.parse(normalized(item.text)) else { return nil }
            guard let mesh = sample(expr,
                                    tint: useHeightGradient ? nil : GraphPalette.rgb(item.colorIndex)) else {
                return nil
            }
            return (item, mesh)
        }
    }

    private func sample(_ expr: Expr, tint: SIMD3<Float>?) -> SurfaceMesh? {
        let n = max(Int(resolution), 16)
        let d = domain
        let step = 2 * d / Double(n - 1)
        let zClamp = 4 * d  // keep asymptotic spikes (tan, 1/x) from swallowing the scene

        var zValues = [Double](repeating: 0, count: n * n)
        var valid = [Bool](repeating: false, count: n * n)
        var zMin = Double.infinity
        var zMax = -Double.infinity

        var context = EvaluationContext()
        for row in 0..<n {
            let y = -d + Double(row) * step
            context.variables["y"] = y
            for col in 0..<n {
                let x = -d + Double(col) * step
                context.variables["x"] = x
                let index = row * n + col
                if let z = try? Evaluator.evaluate(expr, context: context), z.isFinite {
                    let clamped = min(max(z, -zClamp), zClamp)
                    zValues[index] = clamped
                    valid[index] = true
                    zMin = min(zMin, clamped)
                    zMax = max(zMax, clamped)
                }
            }
        }
        guard zMin.isFinite, zMax.isFinite else { return nil }
        let zSpan = max(zMax - zMin, 1e-9)

        var positions = [SIMD3<Float>](repeating: .zero, count: n * n)
        var normals = [SIMD3<Float>](repeating: SIMD3(0, 1, 0), count: n * n)
        var colors = [SIMD4<Float>](repeating: SIMD4(1, 1, 1, 1), count: n * n)

        for row in 0..<n {
            let y = -d + Double(row) * step
            for col in 0..<n {
                let x = -d + Double(col) * step
                let index = row * n + col
                let z = zValues[index]
                positions[index] = SIMD3(Float(x), Float(z), Float(y))

                // Central-difference gradient → surface normal (scene y-up).
                let zL = zValues[row * n + max(col - 1, 0)]
                let zR = zValues[row * n + min(col + 1, n - 1)]
                let zD = zValues[max(row - 1, 0) * n + col]
                let zU = zValues[min(row + 1, n - 1) * n + col]
                let dzdx = Float((zR - zL) / (2 * step))
                let dzdy = Float((zU - zD) / (2 * step))
                normals[index] = simd_normalize(SIMD3(-dzdx, 1, -dzdy))

                let t = (z - zMin) / zSpan
                if let tint {
                    // Palette color shaded by height so overlapping surfaces
                    // stay distinguishable.
                    let shade = Float(0.65 + 0.55 * t)
                    let shaded = simd_clamp(tint * shade, SIMD3(repeating: 0), SIMD3(repeating: 1))
                    colors[index] = SIMD4(shaded.x, shaded.y, shaded.z, 1)
                } else {
                    colors[index] = Self.heightColor(normalized: t)
                }
            }
        }

        var indices: [UInt32] = []
        indices.reserveCapacity((n - 1) * (n - 1) * 6)
        for row in 0..<(n - 1) {
            for col in 0..<(n - 1) {
                let i0 = UInt32(row * n + col)
                let i1 = i0 + 1
                let i2 = i0 + UInt32(n)
                let i3 = i2 + 1
                let quadValid = valid[Int(i0)] && valid[Int(i1)] && valid[Int(i2)] && valid[Int(i3)]
                guard quadValid else { continue }
                indices.append(contentsOf: [i0, i2, i1, i1, i2, i3])
            }
        }

        return SurfaceMesh(positions: positions, normals: normals, colors: colors,
                           indices: indices, zMin: zMin, zMax: zMax,
                           gridSize: n, domain: d, zValues: zValues, valid: valid)
    }

    // MARK: - Intersection lines

    /// Highlight lines for the whole scene: per-surface plane cross-sections
    /// and z = 0 contours, plus intersection curves between every pair of
    /// surfaces (marching squares over the difference field, which is exact
    /// on the shared grid).
    func intersectionLines(for meshes: [(item: Item, mesh: SurfaceMesh)]) -> SurfaceLines {
        var lines = SurfaceLines()
        guard let first = meshes.first?.mesh else { return lines }
        let n = first.gridSize
        let d = first.domain
        let step = 2 * d / Double(n - 1)
        let globalSpan = meshes.map { $0.mesh.zMax - $0.mesh.zMin }.max() ?? 1
        let lift = Float(max(globalSpan, 0.5) * 0.008)

        func coordinate(_ index: Int) -> Double { -d + Double(index) * step }

        for (_, mesh) in meshes {
            appendCrossSections(of: mesh, into: &lines, lift: lift)
            // z = 0 contour: field is the surface height itself.
            marchingSquares(gridSize: n, coordinate: coordinate,
                            field: { row, col in
                                mesh.valid[row * n + col] ? mesh.zValues[row * n + col] : nil
                            },
                            height: { _, _ in Double(lift) },
                            points: &lines.contourPoints, indices: &lines.contourIndices)
        }

        // Surface–surface intersection curves.
        for a in meshes.indices {
            for b in meshes.indices where b > a {
                let meshA = meshes[a].mesh
                let meshB = meshes[b].mesh
                marchingSquares(gridSize: n, coordinate: coordinate,
                                field: { row, col in
                                    let index = row * n + col
                                    guard meshA.valid[index], meshB.valid[index] else { return nil }
                                    return meshA.zValues[index] - meshB.zValues[index]
                                },
                                height: { index0, fraction in
                                    // Height along the crossing edge, taken from surface A
                                    // (both surfaces agree there by construction).
                                    let (i0, i1) = index0
                                    let z0 = meshA.zValues[i0]
                                    let z1 = meshA.zValues[i1]
                                    return z0 + (z1 - z0) * fraction + Double(lift)
                                },
                                points: &lines.surfacePoints, indices: &lines.surfaceIndices)
            }
        }
        return lines
    }

    private func appendCrossSections(of mesh: SurfaceMesh, into lines: inout SurfaceLines, lift: Float) {
        let n = mesh.gridSize
        let d = mesh.domain
        let step = 2 * d / Double(n - 1)
        func coordinate(_ index: Int) -> Double { -d + Double(index) * step }
        func z(_ row: Int, _ col: Int) -> Double { mesh.zValues[row * n + col] }
        func isValid(_ row: Int, _ col: Int) -> Bool { mesh.valid[row * n + col] }

        let zeroCell = min(max(Int((0 + d) / step), 0), n - 2)
        let t = (0 - coordinate(zeroCell)) / step

        var previousIndex: UInt32?
        for row in 0..<n {
            guard isValid(row, zeroCell), isValid(row, zeroCell + 1) else { previousIndex = nil; continue }
            let height = z(row, zeroCell) * (1 - t) + z(row, zeroCell + 1) * t
            lines.crossSectionPoints.append(SIMD3(0, Float(height) + lift, Float(coordinate(row))))
            let index = UInt32(lines.crossSectionPoints.count - 1)
            if let previous = previousIndex {
                lines.crossSectionIndices.append(contentsOf: [previous, index])
            }
            previousIndex = index
        }

        previousIndex = nil
        for col in 0..<n {
            guard isValid(zeroCell, col), isValid(zeroCell + 1, col) else { previousIndex = nil; continue }
            let height = z(zeroCell, col) * (1 - t) + z(zeroCell + 1, col) * t
            lines.crossSectionPoints.append(SIMD3(Float(coordinate(col)), Float(height) + lift, 0))
            let index = UInt32(lines.crossSectionPoints.count - 1)
            if let previous = previousIndex {
                lines.crossSectionIndices.append(contentsOf: [previous, index])
            }
            previousIndex = index
        }
    }

    /// Generic marching squares over a scalar field on the sample grid.
    /// `field` returns nil for invalid samples. `height` receives the two
    /// flat grid indices of the crossed edge plus the interpolation fraction
    /// and returns the scene height for the emitted point.
    private func marchingSquares(gridSize n: Int,
                                 coordinate: (Int) -> Double,
                                 field: (Int, Int) -> Double?,
                                 height: ((Int, Int), Double) -> Double,
                                 points: inout [SIMD3<Float>],
                                 indices: inout [UInt32]) {
        for row in 0..<(n - 1) {
            for col in 0..<(n - 1) {
                let cornerIndices = [(row, col), (row, col + 1), (row + 1, col + 1), (row + 1, col)]
                var values: [Double] = []
                values.reserveCapacity(4)
                for (r, c) in cornerIndices {
                    guard let v = field(r, c) else { values = []; break }
                    values.append(v)
                }
                guard values.count == 4 else { continue }

                var crossings: [SIMD3<Float>] = []
                for i in 0..<4 {
                    let (r0, c0) = cornerIndices[i]
                    let (r1, c1) = cornerIndices[(i + 1) % 4]
                    let v0 = values[i]
                    let v1 = values[(i + 1) % 4]
                    guard (v0 < 0) != (v1 < 0) else { continue }
                    let fraction = v0 / (v0 - v1)
                    let x0 = coordinate(c0), x1 = coordinate(c1)
                    let y0 = coordinate(r0), y1 = coordinate(r1)
                    let h = height((r0 * n + c0, r1 * n + c1), fraction)
                    crossings.append(SIMD3(Float(x0 + (x1 - x0) * fraction),
                                           Float(h),
                                           Float(y0 + (y1 - y0) * fraction)))
                }
                var pair = 0
                while pair + 1 < crossings.count {
                    let base = UInt32(points.count)
                    points.append(crossings[pair])
                    points.append(crossings[pair + 1])
                    indices.append(contentsOf: [base, base + 1])
                    pair += 2
                }
            }
        }
    }

    // MARK: - Persistence & colors

    private func persist() {
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: "surfaceItems")
        }
    }

    /// Cool-to-warm gradient by normalized height (0…1).
    private static func heightColor(normalized t: Double) -> SIMD4<Float> {
        let stops: [(Double, SIMD3<Float>)] = [
            (0.00, SIMD3(0.16, 0.30, 0.75)),   // deep blue
            (0.25, SIMD3(0.10, 0.65, 0.85)),   // cyan
            (0.50, SIMD3(0.22, 0.78, 0.45)),   // green
            (0.75, SIMD3(0.98, 0.80, 0.20)),   // amber
            (1.00, SIMD3(0.95, 0.33, 0.24)),   // red
        ]
        let clamped = min(max(t, 0), 1)
        for i in 0..<(stops.count - 1) {
            let (t0, c0) = stops[i]
            let (t1, c1) = stops[i + 1]
            if clamped <= t1 {
                let f = Float((clamped - t0) / (t1 - t0))
                let mixed = c0 + (c1 - c0) * f
                return SIMD4(mixed.x, mixed.y, mixed.z, 1)
            }
        }
        let last = stops[stops.count - 1].1
        return SIMD4(last.x, last.y, last.z, 1)
    }
}
