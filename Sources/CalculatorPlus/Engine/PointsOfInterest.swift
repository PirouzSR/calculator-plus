import Foundation

/// Numeric root/intersection finder for graphed curves.
enum PointsOfInterest {
    struct Marker: Equatable {
        enum Kind: Equatable {
            case root(curve: Int)                       // f(x) = 0 (x-axis crossing)
            case yIntercept(curve: Int)                 // (0, f(0)) (y-axis crossing)
            case intersection(curveA: Int, curveB: Int) // fᵃ(x) = fᵇ(x)
        }
        let x: Double
        let y: Double
        let kind: Kind
    }

    /// Finds axis crossings for every curve and pairwise curve intersections
    /// inside `xRange`, by sign-change scanning + bisection refinement.
    static func find(curves: [Expr],
                     xRange: ClosedRange<Double>,
                     variables: [String: Double],
                     samples: Int = 600,
                     maxMarkers: Int = 80) -> [Marker] {
        var context = EvaluationContext(angleMode: .radians, variables: variables)
        func value(_ expr: Expr, at x: Double) -> Double? {
            context.variables["x"] = x
            guard let y = try? Evaluator.evaluate(expr, context: context), y.isFinite else { return nil }
            return y
        }

        var markers: [Marker] = []
        let span = xRange.upperBound - xRange.lowerBound
        guard span > 0, span.isFinite, !curves.isEmpty else { return [] }
        let minSeparation = span / 500

        func append(_ marker: Marker) {
            guard markers.count < maxMarkers else { return }
            let duplicate = markers.contains {
                abs($0.x - marker.x) < minSeparation && abs($0.y - marker.y) < minSeparation
            }
            if !duplicate { markers.append(marker) }
        }

        /// Scan g for sign changes; report refined zeros via `report`.
        func scanZeros(_ g: (Double) -> Double?, report: (Double) -> Void) {
            let dx = span / Double(samples)
            var previous: (x: Double, y: Double)?
            for i in 0...samples {
                let x = xRange.lowerBound + Double(i) * dx
                guard let y = g(x) else { previous = nil; continue }
                if y == 0 { report(x); previous = (x, y); continue }
                if let prev = previous, (prev.y < 0) != (y < 0) {
                    // Bisection: converges to the crossing (or the asymptote —
                    // rejected below by the residual check).
                    var (a, b) = (prev.x, x)
                    var (fa, _) = (prev.y, y)
                    for _ in 0..<60 {
                        let mid = (a + b) / 2
                        guard let fm = g(mid) else { break }
                        if (fa < 0) == (fm < 0) { a = mid; fa = fm } else { b = mid }
                    }
                    let mid = (a + b) / 2
                    if let residual = g(mid) {
                        let tolerance = 1e-6 * max(1.0, min(abs(prev.y), abs(y)))
                        if abs(residual) <= tolerance { report(mid) }
                    }
                }
                previous = (x, y)
            }
        }

        for (index, expr) in curves.enumerated() {
            // x-axis crossings.
            scanZeros({ value(expr, at: $0) }) { x in
                append(Marker(x: x, y: 0, kind: .root(curve: index)))
            }
            // y-axis crossing.
            if xRange.contains(0), let y = value(expr, at: 0) {
                append(Marker(x: 0, y: y, kind: .yIntercept(curve: index)))
            }
        }

        for a in curves.indices {
            for b in curves.indices where b > a {
                scanZeros({ x in
                    guard let ya = value(curves[a], at: x), let yb = value(curves[b], at: x) else { return nil }
                    return ya - yb
                }) { x in
                    if let y = value(curves[a], at: x) {
                        append(Marker(x: x, y: y, kind: .intersection(curveA: a, curveB: b)))
                    }
                }
            }
        }
        return markers
    }
}
