import Foundation

enum AngleMode: String, Codable, CaseIterable, Sendable {
    case radians = "Rad"
    case degrees = "Deg"
}

struct EvaluationContext: Sendable {
    var angleMode: AngleMode = .radians
    var variables: [String: Double] = [:]

    init(angleMode: AngleMode = .radians, variables: [String: Double] = [:]) {
        self.angleMode = angleMode
        self.variables = variables
    }
}

/// Tree-walking evaluator over `Expr`.
enum Evaluator {
    static let constants: [String: Double] = [
        "pi": .pi, "π": .pi,
        "tau": 2 * .pi, "τ": 2 * .pi,
        "e": M_E,
        "phi": (1 + 5.0.squareRoot()) / 2,
        "∞": .infinity, "inf": .infinity,
    ]

    struct Function: Sendable {
        let arity: ClosedRange<Int>
        let apply: @Sendable ([Double], AngleMode) -> Double
    }

    private static func trig(_ f: @escaping @Sendable (Double) -> Double) -> Function {
        Function(arity: 1...1) { args, mode in
            f(mode == .degrees ? args[0] * .pi / 180 : args[0])
        }
    }

    private static func inverseTrig(_ f: @escaping @Sendable (Double) -> Double) -> Function {
        Function(arity: 1...1) { args, mode in
            let r = f(args[0])
            return mode == .degrees ? r * 180 / .pi : r
        }
    }

    private static func plain(_ f: @escaping @Sendable (Double) -> Double) -> Function {
        Function(arity: 1...1) { args, _ in f(args[0]) }
    }

    static let functions: [String: Function] = [
        // Circular trig respects the angle mode; hyperbolic does not.
        "sin": trig(Foundation.sin), "cos": trig(Foundation.cos), "tan": trig(Foundation.tan),
        "asin": inverseTrig(Foundation.asin), "acos": inverseTrig(Foundation.acos), "atan": inverseTrig(Foundation.atan),
        "sinh": plain(Foundation.sinh), "cosh": plain(Foundation.cosh), "tanh": plain(Foundation.tanh),
        "asinh": plain(Foundation.asinh), "acosh": plain(Foundation.acosh), "atanh": plain(Foundation.atanh),
        "sec": trig { 1 / Foundation.cos($0) },
        "csc": trig { 1 / Foundation.sin($0) },
        "cot": trig { 1 / Foundation.tan($0) },
        "ln": plain(Foundation.log),
        "log2": plain(Foundation.log2),
        "exp": plain(Foundation.exp),
        "sqrt": plain(Foundation.sqrt),
        "cbrt": plain(Foundation.cbrt),
        "abs": plain(Foundation.fabs),
        "floor": plain(Foundation.floor),
        "ceil": plain(Foundation.ceil),
        "round": plain { ($0).rounded() },
        "sign": plain { $0 == 0 ? 0 : ($0 < 0 ? -1 : 1) },
        "fact": plain { Foundation.tgamma($0 + 1) },
        // log(x) = log₁₀(x);  log(b, x) = log base b of x.
        "log": Function(arity: 1...2) { args, _ in
            args.count == 1 ? Foundation.log10(args[0]) : Foundation.log(args[1]) / Foundation.log(args[0])
        },
        // root(x, n) = nth root of x (odd integer roots of negatives supported).
        "root": Function(arity: 2...2) { args, _ in
            let (x, n) = (args[0], args[1])
            if x < 0, n.truncatingRemainder(dividingBy: 2) == 1 { return -Foundation.pow(-x, 1 / n) }
            return Foundation.pow(x, 1 / n)
        },
        "mod": Function(arity: 2...2) { args, _ in
            let r = args[0].truncatingRemainder(dividingBy: args[1])
            return (r != 0 && (r < 0) != (args[1] < 0)) ? r + args[1] : r
        },
        "atan2": Function(arity: 2...2) { args, mode in
            let r = Foundation.atan2(args[0], args[1])
            return mode == .degrees ? r * 180 / .pi : r
        },
        "min": Function(arity: 1...Int.max) { args, _ in args.min() ?? .nan },
        "max": Function(arity: 1...Int.max) { args, _ in args.max() ?? .nan },
        "avg": Function(arity: 1...Int.max) { args, _ in args.reduce(0, +) / Double(args.count) },
        "sum": Function(arity: 1...Int.max) { args, _ in args.reduce(0, +) },
        "ncr": Function(arity: 2...2) { args, _ in combinations(args[0], args[1]) },
        "npr": Function(arity: 2...2) { args, _ in permutations(args[0], args[1]) },
        "rand": Function(arity: 0...0) { _, _ in Double.random(in: 0..<1) },
        "gcd": Function(arity: 2...2) { args, _ in
            var (a, b) = (abs(args[0].rounded()), abs(args[1].rounded()))
            while b != 0 { (a, b) = (b, a.truncatingRemainder(dividingBy: b)) }
            return a
        },
    ]

    private static func combinations(_ n: Double, _ r: Double) -> Double {
        Foundation.exp(Foundation.lgamma(n + 1) - Foundation.lgamma(r + 1) - Foundation.lgamma(n - r + 1)).rounded()
    }

    private static func permutations(_ n: Double, _ r: Double) -> Double {
        Foundation.exp(Foundation.lgamma(n + 1) - Foundation.lgamma(n - r + 1)).rounded()
    }

    static func evaluate(_ expr: Expr, context: EvaluationContext = EvaluationContext()) throws -> Double {
        switch expr {
        case .number(let value):
            return value

        case .variable(let name):
            if let value = context.variables[name] { return value }
            if let value = constants[name] { return value }
            if let value = constants[name.lowercased()] { return value }
            throw MathError.unknownIdentifier(name)

        case .unary(let op, let operand):
            let v = try evaluate(operand, context: context)
            switch op {
            case .negate: return -v
            case .factorial: return tgamma(v + 1)
            case .percent: return v / 100
            case .degrees: return v * .pi / 180
            case .sqrt: return Foundation.sqrt(v)
            case .cbrt: return Foundation.cbrt(v)
            }

        case .binary(let op, let lhsExpr, let rhsExpr):
            let lhs = try evaluate(lhsExpr, context: context)
            let rhs = try evaluate(rhsExpr, context: context)
            switch op {
            case .add: return lhs + rhs
            case .subtract: return lhs - rhs
            case .multiply: return lhs * rhs
            case .divide: return lhs / rhs
            case .power:
                // Real-valued odd roots of negative bases: (-8)^(1/3) = -2.
                if lhs < 0, rhs.magnitude < 1, rhs != 0 {
                    let inverse = 1 / rhs
                    if inverse == inverse.rounded(), inverse.rounded().truncatingRemainder(dividingBy: 2) != 0 {
                        return -Foundation.pow(-lhs, rhs)
                    }
                }
                return Foundation.pow(lhs, rhs)
            }

        case .call(let name, let args):
            let key = functions[name] != nil ? name : name.lowercased()
            guard let function = functions[key] else {
                throw MathError.unknownIdentifier(name)
            }
            guard function.arity.contains(args.count) else {
                throw MathError.wrongArgumentCount(function: name)
            }
            let values = try args.map { try evaluate($0, context: context) }
            return function.apply(values, context.angleMode)
        }
    }

    /// Parse + evaluate in one step.
    static func evaluate(_ input: String, context: EvaluationContext = EvaluationContext()) throws -> Double {
        try evaluate(Parser.parse(input), context: context)
    }
}
