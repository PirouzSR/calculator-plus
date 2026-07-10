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

/// Highlight polylines derived from a mesh: coordinate-plane cross-sections
/// (x = 0, y = 0) and the z = 0 level-set contour. Line-list layout
/// (every index pair is one segment).
struct SurfaceLines {
    var crossSectionPoints: [SIMD3<Float>] = []
    var crossSectionIndices: [UInt32] = []
    var contourPoints: [SIMD3<Float>] = []
    var contourIndices: [UInt32] = []

    var isEmpty: Bool { crossSectionIndices.isEmpty && contourIndices.isEmpty }
}

/// Drives the 3D surface mode.
@MainActor @Observable
final class SurfaceModel {
    var text: String {
        didSet { UserDefaults.standard.set(text, forKey: "surfaceExpression") }
    }
    var domain: Double {
        didSet { UserDefaults.standard.set(domain, forKey: "surfaceDomain") }
    }
    var resolution: Double = 130
    var wireframe = false
    var showsIntersections: Bool {
        didSet { UserDefaults.standard.set(showsIntersections, forKey: "surfaceShowsIntersections") }
    }
    var parseError: String?

    init() {
        let defaults = UserDefaults.standard
        text = defaults.string(forKey: "surfaceExpression") ?? "sin(x) cos(y)"
        let storedDomain = defaults.double(forKey: "surfaceDomain")
        domain = storedDomain > 0 ? storedDomain : 6
        showsIntersections = defaults.bool(forKey: "surfaceShowsIntersections")
    }

    /// Samples f over [-domain, domain]² and builds positions/normals/colors.
    /// Returns nil (and sets `parseError`) when the expression doesn't parse.
    func buildMesh() -> SurfaceMesh? {
        let expr: Expr
        do {
            expr = try Parser.parse(text)
            let unknown = expr.variables.subtracting(["x", "y"]).subtracting(Evaluator.constants.keys)
            guard unknown.isEmpty else {
                parseError = "Unknown variable: \(unknown.sorted().joined(separator: ", "))"
                return nil
            }
        } catch {
            parseError = (error as? MathError)?.errorDescription ?? "Invalid expression"
            return nil
        }
        parseError = nil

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
        guard zMin.isFinite, zMax.isFinite else {
            parseError = "No finite values on this domain"
            return nil
        }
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

                colors[index] = Self.heightColor(normalized: (z - zMin) / zSpan)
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

    /// Extracts highlight lines from a built mesh: the x = 0 and y = 0
    /// plane cross-sections and the z = 0 contour (marching squares).
    /// Lines float slightly above the surface to avoid z-fighting.
    func intersectionLines(for mesh: SurfaceMesh) -> SurfaceLines {
        let n = mesh.gridSize
        let d = mesh.domain
        let step = 2 * d / Double(n - 1)
        let lift = Float(max(mesh.zMax - mesh.zMin, 0.5) * 0.008)
        var lines = SurfaceLines()

        func z(_ row: Int, _ col: Int) -> Double { mesh.zValues[row * n + col] }
        func isValid(_ row: Int, _ col: Int) -> Bool { mesh.valid[row * n + col] }
        func coordinate(_ index: Int) -> Double { -d + Double(index) * step }

        // Index of the grid interval containing zero (grids are symmetric,
        // so it always exists for d > 0).
        let zeroCell = min(max(Int((0 + d) / step), 0), n - 2)
        let t = (0 - coordinate(zeroCell)) / step

        // x = 0 cross-section: interpolate between columns around x = 0.
        var previousIndex: UInt32?
        for row in 0..<n {
            guard isValid(row, zeroCell), isValid(row, zeroCell + 1) else { previousIndex = nil; continue }
            let height = z(row, zeroCell) * (1 - t) + z(row, zeroCell + 1) * t
            let point = SIMD3<Float>(0, Float(height) + lift, Float(coordinate(row)))
            lines.crossSectionPoints.append(point)
            let index = UInt32(lines.crossSectionPoints.count - 1)
            if let previous = previousIndex {
                lines.crossSectionIndices.append(contentsOf: [previous, index])
            }
            previousIndex = index
        }

        // y = 0 cross-section: interpolate between rows around y = 0.
        previousIndex = nil
        for col in 0..<n {
            guard isValid(zeroCell, col), isValid(zeroCell + 1, col) else { previousIndex = nil; continue }
            let height = z(zeroCell, col) * (1 - t) + z(zeroCell + 1, col) * t
            let point = SIMD3<Float>(Float(coordinate(col)), Float(height) + lift, 0)
            lines.crossSectionPoints.append(point)
            let index = UInt32(lines.crossSectionPoints.count - 1)
            if let previous = previousIndex {
                lines.crossSectionIndices.append(contentsOf: [previous, index])
            }
            previousIndex = index
        }

        // z = 0 contour via marching squares.
        for row in 0..<(n - 1) {
            for col in 0..<(n - 1) {
                guard isValid(row, col), isValid(row, col + 1),
                      isValid(row + 1, col), isValid(row + 1, col + 1) else { continue }
                let corners = [
                    (x: coordinate(col), y: coordinate(row), z: z(row, col)),
                    (x: coordinate(col + 1), y: coordinate(row), z: z(row, col + 1)),
                    (x: coordinate(col + 1), y: coordinate(row + 1), z: z(row + 1, col + 1)),
                    (x: coordinate(col), y: coordinate(row + 1), z: z(row + 1, col)),
                ]
                var crossings: [SIMD3<Float>] = []
                for i in 0..<4 {
                    let a = corners[i]
                    let b = corners[(i + 1) % 4]
                    guard (a.z < 0) != (b.z < 0) else { continue }
                    let f = a.z / (a.z - b.z)
                    crossings.append(SIMD3(Float(a.x + (b.x - a.x) * f),
                                           lift,
                                           Float(a.y + (b.y - a.y) * f)))
                }
                var pair = 0
                while pair + 1 < crossings.count {
                    let base = UInt32(lines.contourPoints.count)
                    lines.contourPoints.append(crossings[pair])
                    lines.contourPoints.append(crossings[pair + 1])
                    lines.contourIndices.append(contentsOf: [base, base + 1])
                    pair += 2
                }
            }
        }
        return lines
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
