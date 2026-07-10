import Testing
import Foundation

/// Builds a filled block segment from plain strings, for test brevity.
private func block(_ kind: MathBlockKind, _ slots: [String]) -> MathSegment {
    var segment = MathSegment.block(kind)
    segment.slots = slots.map { [MathSegment.text($0)] }
    return segment
}

private func serialize(_ segments: [MathSegment]) -> String {
    MathEquation.wolframText(of: segments)
}

private func validationError(_ segments: [MathSegment]) -> String? {
    MathEquation.validationError(in: segments)
}

@Suite("Equation serialization")
struct SerializationTests {
    @Test func basicBlocks() {
        #expect(serialize([block(.fraction, ["1", "2"])]) == "(1)/(2)")
        #expect(serialize([block(.sqrt, ["x + 1"])]) == "sqrt(x + 1)")
        #expect(serialize([.text("x"), block(.power, ["2"])]) == "x ^(2)")
        #expect(serialize([block(.matrix2x2, ["a", "b", "c", "d"])]) == "{{a, b}, {c, d}}")
    }

    @Test func definiteIntegral() {
        let integral = block(.integral, ["0", "3", "x^2", "x"])
        #expect(serialize([integral]) == "integral_(0)^(3) (x^2) dx")
    }

    @Test func indefiniteIntegralWithEmptyBounds() {
        let integral = block(.integral, ["", "", "sin(x)", "x"])
        #expect(serialize([integral]) == "integrate (sin(x)) dx")
        #expect(validationError([integral]) == nil)
    }

    @Test func integralVariableDefaultsToX() {
        let integral = block(.integral, ["", "", "sin(x)", ""])
        #expect(serialize([integral]) == "integrate (sin(x)) dx")
    }

    @Test func halfFilledIntegralBoundsError() {
        let integral = block(.integral, ["0", "", "x^2", "x"])
        #expect(validationError([integral]) != nil)
    }

    @Test func nestedFractionInsideIntegral() {
        var integral = MathSegment.block(.integral)
        integral.slots = [
            [.text("0")], [.text("3")],
            [block(.fraction, ["x sin(x/2)", "sqrt(cos(x) - cos(3))"])],
            [.text("x")],
        ]
        #expect(serialize([integral])
                == "integral_(0)^(3) ((x sin(x/2))/(sqrt(cos(x) - cos(3)))) dx")
        #expect(validationError([integral]) == nil)
    }

    @Test func nestedBlockInsertionAtFocusedSlot() {
        var line: [MathSegment] = [MathSegment.block(.integral)]
        let integrandTextID = line[0].slots[2][0].id
        let focus = MathEquation.insertBlock(.fraction, afterText: integrandTextID, in: &line)
        #expect(focus != nil)
        // The fraction must live inside the integral's integrand slot,
        // not at the top level.
        #expect(line.count == 1)
        #expect(line[0].slots[2].contains { $0.blockKind == .fraction })
    }

    @Test func unboundedSum() {
        let sum = block(.sum, ["", "", "", "1/n^2"])
        #expect(serialize([sum]) == "sum (1/n^2)")
        #expect(validationError([sum]) == nil)
    }

    @Test func sumUpperBoundDefaultsToInfinity() {
        let sum = block(.sum, ["n", "1", "", "1/n^2"])
        #expect(serialize([sum]) == "sum_(n=1)^(infinity) (1/n^2)")
        #expect(validationError([sum]) == nil)
    }

    @Test func nthRootDegreeDefaultsToSqrt() {
        #expect(serialize([block(.nthRoot, ["", "x"])]) == "sqrt(x)")
        #expect(serialize([block(.nthRoot, ["3", "x"])]) == "(x)^(1/(3))")
    }

    @Test func derivativeAndLimitVariableDefaults() {
        #expect(serialize([block(.derivative, ["", "x^2"])]) == "d/dx (x^2)")
        #expect(serialize([block(.limit, ["", "0", "sin(x)/x"])])
                == "limit of (sin(x)/x) as x -> 0")
    }

    @Test func requiredSlotsStillValidate() {
        #expect(validationError([block(.fraction, ["1", ""])]) != nil)
        #expect(validationError([block(.sqrt, [""])]) != nil)
        #expect(validationError([block(.limit, ["x", "", "sin(x)"])]) != nil)
        #expect(validationError([block(.matrix2x2, ["a", "b", "c", ""])]) != nil)
        #expect(validationError([block(.integral, ["0", "1", "", "x"])]) != nil)
    }

    @Test func treeEditingByTextID() {
        var line: [MathSegment] = [.text("solve")]
        let id = line[0].id
        #expect(MathEquation.setText("solve 2x = 4", id: id, in: &line))
        #expect(MathEquation.textValue(id: id, in: line) == "solve 2x = 4")
        #expect(MathEquation.removeSegment(id: id, in: &line))
        // A line never goes fully empty — an empty text segment remains.
        #expect(line.count == 1)
        #expect(line[0].textValue.isEmpty)
    }

    @Test func codableRoundTrip() throws {
        var integral = MathSegment.block(.integral)
        integral.slots[2] = [block(.fraction, ["1", "x"])]
        let original: [MathSegment] = [.text("evaluate"), integral]
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode([MathSegment].self, from: data)
        #expect(decoded == original)
        #expect(serialize(decoded) == serialize(original))
    }
}
