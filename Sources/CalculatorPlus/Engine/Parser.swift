import Foundation

/// Abstract syntax tree for parsed expressions.
indirect enum Expr: Equatable, Sendable {
    case number(Double)
    case variable(String)
    case unary(UnaryOp, Expr)
    case binary(BinaryOp, Expr, Expr)
    case call(String, [Expr])
}

enum UnaryOp: Equatable, Sendable {
    case negate, factorial, percent, degrees, sqrt, cbrt
}

enum BinaryOp: Equatable, Sendable {
    case add, subtract, multiply, divide, power
}

/// Pratt (precedence-climbing) parser.
///
/// Supports implicit multiplication (`2x`, `2(x+1)`, `x sin(x)`, `(a)(b)`),
/// right-associative `^`, prefix `√`/`∛`/unary minus, and postfix `!`, `%`, `°`.
struct Parser {
    private let tokens: [Token]
    private var position = 0

    private init(tokens: [Token]) { self.tokens = tokens }

    static func parse(_ input: String) throws -> Expr {
        let tokens = try Lexer.tokenize(input)
        guard !tokens.isEmpty else { throw MathError.emptyExpression }
        var parser = Parser(tokens: tokens)
        let expr = try parser.parseExpression(minBP: 0)
        guard parser.peek() == nil else { throw MathError.unexpectedToken }
        return expr
    }

    private func peek() -> Token? {
        position < tokens.count ? tokens[position] : nil
    }

    private mutating func advance() -> Token? {
        defer { position += 1 }
        return peek()
    }

    private mutating func expect(_ token: Token) throws {
        guard peek() == token else { throw MathError.unmatchedParenthesis }
        position += 1
    }

    // Binding powers. Higher binds tighter.
    private static let additiveBP = (left: 10, right: 11)
    private static let multiplicativeBP = (left: 20, right: 21)
    private static let unaryBP = 26          // -x^2 == -(x^2); (-2)x == -2x
    private static let powerBP = (left: 40, right: 39)  // right-associative
    private static let postfixBP = 50

    private mutating func parseExpression(minBP: Int) throws -> Expr {
        var lhs = try parsePrefix()

        loop: while let token = peek() {
            switch token {
            case .plus, .minus:
                guard Self.additiveBP.left > minBP else { break loop }
                position += 1
                let rhs = try parseExpression(minBP: Self.additiveBP.right)
                lhs = .binary(token == .plus ? .add : .subtract, lhs, rhs)
            case .star, .slash:
                guard Self.multiplicativeBP.left > minBP else { break loop }
                position += 1
                let rhs = try parseExpression(minBP: Self.multiplicativeBP.right)
                lhs = .binary(token == .star ? .multiply : .divide, lhs, rhs)
            case .caret:
                guard Self.powerBP.left > minBP else { break loop }
                position += 1
                let rhs = try parseExpression(minBP: Self.powerBP.right)
                lhs = .binary(.power, lhs, rhs)
            case .bang:
                guard Self.postfixBP > minBP else { break loop }
                position += 1
                lhs = .unary(.factorial, lhs)
            case .percent:
                guard Self.postfixBP > minBP else { break loop }
                position += 1
                lhs = .unary(.percent, lhs)
            case .degree:
                guard Self.postfixBP > minBP else { break loop }
                position += 1
                lhs = .unary(.degrees, lhs)
            case .number, .identifier, .lparen, .sqrtPrefix, .cbrtPrefix:
                // Implicit multiplication: adjacency of two value expressions.
                guard Self.multiplicativeBP.left > minBP else { break loop }
                let rhs = try parseExpression(minBP: Self.multiplicativeBP.right)
                lhs = .binary(.multiply, lhs, rhs)
            default:
                break loop
            }
        }
        return lhs
    }

    private mutating func parsePrefix() throws -> Expr {
        guard let token = advance() else { throw MathError.unexpectedEnd }
        switch token {
        case .number(let value):
            return .number(value)
        case .minus:
            return .unary(.negate, try parseExpression(minBP: Self.unaryBP))
        case .plus:
            return try parseExpression(minBP: Self.unaryBP)
        case .sqrtPrefix:
            return .unary(.sqrt, try parseExpression(minBP: Self.unaryBP))
        case .cbrtPrefix:
            return .unary(.cbrt, try parseExpression(minBP: Self.unaryBP))
        case .identifier(let name):
            if peek() == .lparen {
                position += 1
                var args: [Expr] = []
                if peek() != .rparen {
                    while true {
                        args.append(try parseExpression(minBP: 0))
                        if peek() == .comma { position += 1; continue }
                        break
                    }
                }
                try expect(.rparen)
                return .call(name, args)
            }
            return .variable(name)
        case .lparen:
            let inner = try parseExpression(minBP: 0)
            try expect(.rparen)
            return inner
        default:
            throw MathError.unexpectedToken
        }
    }
}

extension Expr {
    /// All variable names referenced by the expression (excluding function names).
    var variables: Set<String> {
        switch self {
        case .number: return []
        case .variable(let name): return [name]
        case .unary(_, let operand): return operand.variables
        case .binary(_, let lhs, let rhs): return lhs.variables.union(rhs.variables)
        case .call(_, let args): return args.reduce(into: Set<String>()) { $0.formUnion($1.variables) }
        }
    }
}
