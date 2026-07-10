import Foundation

/// A single lexical token of the expression language.
enum Token: Equatable, Sendable {
    case number(Double)
    case identifier(String)
    case plus, minus, star, slash, caret
    case bang            // postfix factorial
    case percent         // postfix percent (x/100)
    case degree          // postfix degree sign (x·π/180)
    case sqrtPrefix      // prefix √
    case cbrtPrefix      // prefix ∛
    case lparen, rparen, comma
}

enum MathError: Error, LocalizedError, Equatable {
    case unexpectedCharacter(Character)
    case unexpectedToken
    case unexpectedEnd
    case unmatchedParenthesis
    case unknownIdentifier(String)
    case wrongArgumentCount(function: String)
    case emptyExpression

    var errorDescription: String? {
        switch self {
        case .unexpectedCharacter(let c): return "Unexpected character “\(c)”"
        case .unexpectedToken: return "Malformed expression"
        case .unexpectedEnd: return "Expression is incomplete"
        case .unmatchedParenthesis: return "Unmatched parenthesis"
        case .unknownIdentifier(let name): return "Unknown name “\(name)”"
        case .wrongArgumentCount(let f): return "Wrong number of arguments for \(f)()"
        case .emptyExpression: return "Empty expression"
        }
    }
}

/// Converts an input string into tokens. Accepts both plain ASCII operators
/// and the pretty Unicode variants the UI inserts (× ÷ − √ ∛ π °).
enum Lexer {
    static func tokenize(_ input: String) throws -> [Token] {
        var tokens: [Token] = []
        let chars = Array(input)
        var i = 0

        func isDigit(_ c: Character) -> Bool { c.isNumber && c.isASCII }
        func isIdentifierStart(_ c: Character) -> Bool {
            (c.isLetter && c != "π" && c != "τ" && c != "e") || c == "_" || c.isLetter
        }

        while i < chars.count {
            let c = chars[i]
            switch c {
            case " ", "\t", "\n":
                i += 1
            case "+":
                tokens.append(.plus); i += 1
            case "-", "−", "–":
                tokens.append(.minus); i += 1
            case "*", "×", "·":
                tokens.append(.star); i += 1
            case "/", "÷":
                tokens.append(.slash); i += 1
            case "^":
                tokens.append(.caret); i += 1
            case "!":
                tokens.append(.bang); i += 1
            case "%":
                tokens.append(.percent); i += 1
            case "°":
                tokens.append(.degree); i += 1
            case "√":
                tokens.append(.sqrtPrefix); i += 1
            case "∛":
                tokens.append(.cbrtPrefix); i += 1
            case "(":
                tokens.append(.lparen); i += 1
            case ")":
                tokens.append(.rparen); i += 1
            case ",":
                tokens.append(.comma); i += 1
            case _ where isDigit(c) || c == ".":
                var j = i
                var sawDot = false
                while j < chars.count, isDigit(chars[j]) || (chars[j] == "." && !sawDot) {
                    if chars[j] == "." { sawDot = true }
                    j += 1
                }
                // Scientific-notation exponent: uppercase E only ("e" is Euler's number).
                if j < chars.count, chars[j] == "E" {
                    var k = j + 1
                    if k < chars.count, chars[k] == "+" || chars[k] == "-" || chars[k] == "−" { k += 1 }
                    if k < chars.count, isDigit(chars[k]) {
                        while k < chars.count, isDigit(chars[k]) { k += 1 }
                        j = k
                    }
                }
                let text = String(chars[i..<j]).replacingOccurrences(of: "−", with: "-")
                guard text != ".", let value = Double(text) else {
                    throw MathError.unexpectedCharacter(c)
                }
                tokens.append(.number(value))
                i = j
            case _ where c.isLetter:
                var j = i
                // Single-character Unicode constants stand alone (2π, 3τ, πe …).
                if c == "π" || c == "τ" {
                    tokens.append(.identifier(String(c)))
                    i += 1
                    continue
                }
                while j < chars.count, chars[j].isLetter || (isDigit(chars[j]) && j > i) {
                    if chars[j] == "π" || chars[j] == "τ" { break }
                    j += 1
                }
                tokens.append(.identifier(String(chars[i..<j])))
                i = j
            case "∞":
                tokens.append(.identifier("∞")); i += 1
            default:
                throw MathError.unexpectedCharacter(c)
            }
        }
        return tokens
    }
}
