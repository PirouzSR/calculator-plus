import Testing
import Foundation

// Test helper over the app's own AST evaluator (Lexer → Parser → Evaluator).
// This is a closed math-expression interpreter, not code execution.
private func eval(_ input: String, angleMode: AngleMode = .radians, variables: [String: Double] = [:]) throws -> Double {
    try Evaluator.evaluate(input, context: EvaluationContext(angleMode: angleMode, variables: variables))
}

@Suite("Arithmetic & precedence")
struct ArithmeticTests {
    @Test func basicOperations() throws {
        #expect(try eval("2+3") == 5)
        #expect(try eval("7-10") == -3)
        #expect(try eval("6*7") == 42)
        #expect(try eval("1/4") == 0.25)
    }

    @Test func precedenceAndAssociativity() throws {
        #expect(try eval("2+3*4") == 14)
        #expect(try eval("1-2-3") == -4)
        #expect(try eval("100/10/2") == 5)
        #expect(try eval("2^3^2") == 512)      // right-associative
        #expect(try eval("-3^2") == -9)        // unary minus binds looser than ^
        #expect(try eval("(-3)^2") == 9)
        #expect(try eval("2^-2") == 0.25)
    }

    @Test func unicodeOperators() throws {
        #expect(try eval("8÷2×3") == 12)
        #expect(try eval("9−12") == -3)
        #expect(try eval("√16") == 4)
        #expect(try eval("∛27") == 3)
        #expect(try eval("√(9+16)") == 5)
    }

    @Test func implicitMultiplication() throws {
        #expect(try eval("2(3+4)") == 14)
        #expect(try eval("(2)(3)") == 6)
        #expect(try eval("2π") == 2 * Double.pi)
        #expect(try eval("3x", variables: ["x": 5]) == 15)
        #expect(try eval("x sin(0)", variables: ["x": 5]) == 0)
        #expect(try eval("2√9") == 6)
    }

    @Test func postfixOperators() throws {
        #expect(try eval("5!") == 120)
        #expect(try eval("3!!") == 720)
        #expect(try eval("50%") == 0.5)
        #expect(try eval("200*10%") == 20)
        #expect(abs(try eval("180°") - Double.pi) < 1e-12)
        #expect(try eval("2^3!") == 64)        // factorial binds tighter than ^ rhs? 3! = 6 → 2^6
    }

    @Test func scientificNotation() throws {
        #expect(try eval("5E3") == 5000)
        #expect(try eval("1.5E-2") == 0.015)
        #expect(try eval("2E3+1") == 2001)
    }
}

@Suite("Functions & constants")
struct FunctionTests {
    @Test func trigRadians() throws {
        #expect(abs(try eval("sin(pi/2)") - 1) < 1e-12)
        #expect(abs(try eval("cos(π)") + 1) < 1e-12)
        #expect(abs(try eval("tan(pi/4)") - 1) < 1e-12)
    }

    @Test func trigDegrees() throws {
        #expect(abs(try eval("sin(90)", angleMode: .degrees) - 1) < 1e-12)
        #expect(abs(try eval("cos(60)", angleMode: .degrees) - 0.5) < 1e-12)
        #expect(abs(try eval("asin(1)", angleMode: .degrees) - 90) < 1e-12)
    }

    @Test func hyperbolicIgnoresAngleMode() throws {
        #expect(abs(try eval("sinh(1)", angleMode: .degrees) - sinh(1)) < 1e-12)
    }

    @Test func logsAndRoots() throws {
        #expect(abs(try eval("ln(e)") - 1) < 1e-12)
        #expect(try eval("log(1000)") == 3)
        #expect(abs(try eval("log(2, 8)") - 3) < 1e-12)
        #expect(try eval("log2(32)") == 5)
        #expect(try eval("root(32, 5)") == 2)
        #expect(try eval("root(-8, 3)") == -2)
        #expect(try eval("(-8)^(1/3)") == -2)
    }

    @Test func combinatorics() throws {
        #expect(try eval("ncr(10, 3)") == 120)
        #expect(try eval("npr(5, 2)") == 20)
        #expect(try eval("gcd(84, 36)") == 12)
        #expect(try eval("mod(-7, 3)") == 2)
    }

    @Test func variadics() throws {
        #expect(try eval("min(3, 1, 2)") == 1)
        #expect(try eval("max(3, 1, 2)") == 3)
        #expect(try eval("avg(1, 2, 3, 4)") == 2.5)
    }

    @Test func constants() throws {
        #expect(try eval("tau") == 2 * Double.pi)
        #expect(abs(try eval("phi") - 1.618033988749895) < 1e-12)
        #expect(try eval("e^0") == 1)
    }

    @Test func variables() throws {
        #expect(try eval("x^2+y", variables: ["x": 3, "y": 1]) == 10)
        #expect(try eval("ans*2", variables: ["ans": 21]) == 42)
    }

    @Test func freeVariableDetection() throws {
        let expr = try Parser.parse("a x^2 + b x + sin(c)")
        #expect(expr.variables == ["a", "b", "c", "x"])
    }
}

@Suite("Errors")
struct ErrorTests {
    @Test func malformedExpressions() {
        #expect(throws: MathError.self) { try eval("2+") }
        #expect(throws: MathError.self) { try eval("(1+2") }
        #expect(throws: MathError.self) { try eval("") }
        #expect(throws: MathError.self) { try eval("bogus(3)") }
        #expect(throws: MathError.self) { try eval("nosuchvar") }
        #expect(throws: MathError.self) { try eval("log(1, 2, 3)") }
    }

    @Test func nonFiniteResults() throws {
        #expect(try eval("1/0").isInfinite)
        #expect(try eval("0/0").isNaN)
        #expect(try eval("sqrt(-1)").isNaN)
    }
}

@Suite("Formatting")
struct FormatterTests {
    @Test func prettyBasics() {
        #expect(ResultFormatter.pretty(0) == "0")
        #expect(ResultFormatter.pretty(42) == "42")
        #expect(ResultFormatter.pretty(1234.5) == "1,234.5")
        #expect(ResultFormatter.pretty(0.1 + 0.2) == "0.3")
        #expect(ResultFormatter.pretty(-0.0) == "0")
    }

    @Test func prettyExtremes() {
        #expect(ResultFormatter.pretty(Double.nan) == "Undefined")
        #expect(ResultFormatter.pretty(Double.infinity) == "∞")
        #expect(ResultFormatter.pretty(1e15).contains("×10¹⁵"))
        #expect(ResultFormatter.pretty(2.5e-9).contains("×10⁻⁹"))
    }

    @Test func plainRoundTripsThroughLexer() throws {
        for value in [1234.5, -0.001, 1e15, 6.02e23, -2.5e-9, 42.0] {
            let text = ResultFormatter.plain(value)
            let parsed = try eval(text)
            #expect(abs(parsed - value) <= abs(value) * 1e-9)
        }
    }
}

@Suite("Points of interest")
struct PointsOfInterestTests {
    @Test func rootsAndIntercepts() throws {
        let parabola = try Parser.parse("x^2 - 4")
        let markers = PointsOfInterest.find(curves: [parabola], xRange: -5...5, variables: [:])
        let roots = markers.filter { if case .root = $0.kind { return true }; return false }
        #expect(roots.count == 2)
        #expect(roots.contains { abs($0.x - 2) < 1e-6 })
        #expect(roots.contains { abs($0.x + 2) < 1e-6 })
        let intercepts = markers.filter { if case .yIntercept = $0.kind { return true }; return false }
        #expect(intercepts.count == 1)
        #expect(abs(intercepts[0].y + 4) < 1e-9)
    }

    @Test func curveIntersections() throws {
        let line = try Parser.parse("x")
        let curve = try Parser.parse("x^2")
        let markers = PointsOfInterest.find(curves: [line, curve], xRange: -3...3, variables: [:])
        let crossings = markers.filter { if case .intersection = $0.kind { return true }; return false }
        // x = x² at x = 0 and x = 1 (x = 0 dedupes against the shared root marker).
        #expect(crossings.contains { abs($0.x - 1) < 1e-6 && abs($0.y - 1) < 1e-6 })
    }

    @Test func asymptotesAreNotRoots() throws {
        let tangent = try Parser.parse("tan(x)")
        let markers = PointsOfInterest.find(curves: [tangent], xRange: 1...2, variables: [:])
        // tan crosses ±∞ at π/2 ≈ 1.5708 — must not be reported as a root.
        let roots = markers.filter { if case .root = $0.kind { return true }; return false }
        #expect(roots.isEmpty)
    }

    @Test func slidersAffectRoots() throws {
        let curve = try Parser.parse("x - a")
        let markers = PointsOfInterest.find(curves: [curve], xRange: -10...10, variables: ["a": 3])
        #expect(markers.contains { if case .root = $0.kind { return abs($0.x - 3) < 1e-6 }; return false })
    }
}
